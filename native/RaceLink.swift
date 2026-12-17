import AppKit
import Network
import CryptoKit
import Security

/// A two-driver private race. The listener and both peers run on the main queue.
/// The rendered views are independent, but both computers feed exactly the
/// same quantized controls to the 120 Hz simulation in two-tick steps.
final class RaceLink {
    // Each peer simulates the same inputs locally. Different steering or
    // tyre models would silently diverge in the first corner.
    private static let version = 6
    struct Configuration: Equatable {
        var circuit, surface, daylight, compound, setup, laps, selection: Int
        fileprivate var valid: Bool {
            (0...3).contains(circuit) && (0...3).contains(surface) && (0...3).contains(daylight) &&
            (0...3).contains(compound) && (0...2).contains(setup) && [1,3,5].contains(laps) &&
            (0..<Grid.count).contains(selection)
        }
        fileprivate var packet: Data {
            Data([65,80,88,RaceLink.version,circuit,surface,daylight,compound,setup,laps,selection,0].map(UInt8.init))
        }
        fileprivate static func unpack(_ data:Data) -> Self? {
            let a=data.map(Int.init)
            guard a.count == 12, a.prefix(4).elementsEqual([65,80,88,RaceLink.version]), a[11]==0 else {return nil}
            let c=Self(circuit:a[4],surface:a[5],daylight:a[6],compound:a[7],setup:a[8],laps:a[9],selection:a[10])
            return c.valid ? c:nil
        }
    }

    struct Frame {
        let inputs:[DriverInput]
        let pits:[Bool]
    }

    // The stream is TLS-protected and ordered. Sequence numbers catch missed
    // samples and incompatible clients before advancing the simulation.
    private struct Sample {
        var input = DriverInput()
        var pit = false

        func packet(_ sequence:UInt32) -> Data {
            func quantize(_ x:Double) -> UInt16 {
                UInt16((min(1,max(0,x))*4096).rounded())
            }
            var d=Data()
            for shift in [24,16,8,0] {d.append(UInt8(truncatingIfNeeded:sequence>>shift))}
            for v in [quantize(input.gas),quantize(input.brake),quantize((input.steer+1)*0.5)] {
                d.append(UInt8(v>>8))
                d.append(UInt8(truncatingIfNeeded:v))
            }
            d.append(input.boost ? 1:0); d.append(pit ? 1:0)
            return d
        }
        static func unpack(_ packet:Data,_ sequence:UInt32) -> Self? {
            let a=Array(packet)
            guard a.count==12, a.prefix(4).reduce(UInt32(0),{$0<<8|UInt32($1)})==sequence,
                  a[10]<2, a[11]<2 else {return nil}
            func value(_ i:Int)->Double { Double(Int(a[i])*256+Int(a[i+1]))/4096 }
            let gas=value(4), brake=value(6), turn=value(8)
            guard max(gas,brake,turn)<=1 else {return nil}
            return Self(input:DriverInput(gas:gas,brake:brake,steer:turn*2-1,boost:a[10]==1),pit:a[11]==1)
        }
    }

    private static let port:NWEndpoint.Port=47156
    private static let ahead=4
    private static let keyError="The encrypted handshake failed. Check the room key and game version."
    private(set) var index=0
    private var listener:NWListener?
    private var peer:NWConnection?
    private var timer:Timer?
    private var deadline=0.0
    private var alert:NSAlert?
    private var ready:((Configuration)->Void)?
    private var stopped:((String)->Void)?
    private var local=[Sample](), remote=[Sample]()
    private var sent:UInt32=0, received:UInt32=0
    private var pendingPit=false, running=false, classified=false
    private var settings:Configuration?

    private static func localAddress(_ ip:IPv4Address) -> Bool {
        let a=Array(ip.rawValue)
        return a[0]==10 || a[0]==127 || (a[0]==192 && a[1]==168) ||
                (a[0]==172 && (16...31).contains(a[1])) || (a[0]==169 && a[1]==254)
    }

    // Direct play accepts numeric unicast addresses. No directory, DNS lookup,
    // public IP discovery or automatic port mapping is involved.
    private static func allowed(_ ip:IPv4Address, direct:Bool) -> Bool {
        if localAddress(ip) {return true}
        guard direct else {return false}
        let a=Array(ip.rawValue)
        switch (a[0],a[1],a[2]) {
        case (0,_,_), (224...255,_,_), (100,64...127,_),
             (192,0,0), (192,0,2), (192,88,99), (198,18...19,_),
             (198,51,100), (203,0,113):return false
        default:return true
        }
    }

    private static func address(_ value:String,direct:Bool=false) -> IPv4Address? {
        guard value.utf8.allSatisfy({$0==46 || (48...57).contains($0)}),
              let ip=IPv4Address(value),allowed(ip,direct:direct) else {return nil}
        return ip
    }

    private static func addresses() -> [String] {
        var first:UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first)==0, let first else {return []}
        defer {freeifaddrs(first)}
        var hosts=[String]()
        for p in sequence(first:first,next:{$0.pointee.ifa_next}) {
            let iface=p.pointee
            guard let addr=iface.ifa_addr, addr.pointee.sa_family == AF_INET,
                  iface.ifa_flags & UInt32(IFF_UP|IFF_RUNNING)==UInt32(IFF_UP|IFF_RUNNING),
                  String(cString:iface.ifa_name).hasPrefix("en") else {continue}
            var name=[CChar](repeating:0,count:Int(NI_MAXHOST))
            if getnameinfo(addr,socklen_t(addr.pointee.sa_len),&name,socklen_t(name.count),nil,0,NI_NUMERICHOST)==0 {
                let value=String(cString:name)
                if let ip=address(value), !ip.isLoopback {hosts.append(value)}
            }
        }
        return hosts
    }

    private static func parameters(_ code:String) -> NWParameters {
        let tls=NWProtocolTLS.Options()
        let sec=tls.securityProtocolOptions
        let label=Data("APEX Riviera LAN v\(Self.version)".utf8)
        let key=HMAC<SHA256>.authenticationCode(for:label,using:SymmetricKey(data:Data(code.utf8)))
        let psk=key.withUnsafeBytes{DispatchData(bytes:$0)}
        let identity=label.withUnsafeBytes{DispatchData(bytes:$0)}
        sec_protocol_options_add_pre_shared_key(sec,psk as __DispatchData,identity as __DispatchData)
        // TLS_PSK_WITH_AES_128_GCM_SHA256 is a TLS 1.2 suite.
        sec_protocol_options_append_tls_ciphersuite(sec,tls_ciphersuite_t(rawValue:0x00a8)!)
        sec_protocol_options_set_min_tls_protocol_version(sec,.TLSv12)
        sec_protocol_options_set_max_tls_protocol_version(sec,.TLSv12)
        let tcp=NWProtocolTCP.Options()
        tcp.noDelay=true
        let configuration=NWParameters(tls:tls,tcp:tcp)
        (configuration.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
        configuration.allowLocalEndpointReuse=true
        configuration.prohibitExpensivePaths=true
        return configuration
    }

    func open(window:NSWindow,configuration:Configuration,ready:@escaping (Configuration)->Void,
              stopped:@escaping (String)->Void) {
        if classified {leave()}
        guard alert==nil,peer==nil,listener==nil,window.attachedSheet==nil else {return}
        self.ready=ready; self.stopped=stopped
        let dialog=NSAlert()
        dialog.messageText="LAN or direct IP"
        dialog.informativeText="Race another Mac using the same game version. The host sets the circuit and race setup. Hosting online accepts an incoming Internet connection on TCP 47156 and requires a reachable IPv4 address."
        dialog.addButton(withTitle:"Host on LAN")
        dialog.addButton(withTitle:"Join by IP")
        dialog.addButton(withTitle:"Host online")
        dialog.addButton(withTitle:"Cancel").keyEquivalent="\u{1b}"
        alert=dialog
        dialog.beginSheetModal(for:window) { [weak self,weak dialog,weak window] answer in
            guard let self,let dialog,self.alert===dialog,let window else {return}
            self.alert=nil
            switch answer {
            case .alertFirstButtonReturn,.alertThirdButtonReturn:
                let direct=answer == .alertThirdButtonReturn
                let hosts=direct ? []:Self.addresses()
                guard direct || !hosts.isEmpty else {self.stop("Connect both Macs to the same Wi-Fi or Ethernet network and try again.");return}
                let code=(0..<(direct ? 6:4)).map{_ in String(format:"%04d",Int.random(in:0...9999))}
                let text = direct ?
                    "Privately share your reachable IPv4 address and the key below with one driver. This direct connection uses TCP 47156. The game does not change your network settings." :
                    "On the other Mac, select Join by IP and enter this address and room key.\n\nHost IP    "+hosts.joined(separator:"  /  ")
                self.waiting(window,direct ? "Waiting for an online driver":"Waiting on your LAN",
                             text+"\n\nThe room closes in two minutes.",key:code.joined(separator:" "))
                self.host(configuration,code.joined(),direct:direct)
            case .alertSecondButtonReturn:self.joinSheet(window)
            default:self.leave()
            }
        }
    }

    private func waiting(_ window:NSWindow,_ title:String,_ description:String,key:String?=nil) {
        let dialog=NSAlert()
        dialog.messageText=title;dialog.informativeText=description
        if let key {
            let code=NSTextField(labelWithString:key)
            code.font = .monospacedDigitSystemFont(ofSize:17,weight:.bold)
            code.isSelectable=true;code.sizeToFit()
            code.setAccessibilityLabel("Room key")
            dialog.accessoryView=code
        }
        dialog.addButton(withTitle:"Cancel").keyEquivalent="\u{1b}"
        alert=dialog
        dialog.beginSheetModal(for:window){ [weak self,weak dialog] _ in
            guard let self,let dialog,self.alert===dialog else {return}
            self.leave()
        }
    }

    private func joinSheet(_ window:NSWindow) {
        let dialog=NSAlert()
        dialog.messageText="Join by IP"
        dialog.informativeText="Enter the host’s IPv4 address and the room key. LAN keys have 16 digits and online keys have 24."
        dialog.addButton(withTitle:"Join")
        dialog.addButton(withTitle:"Cancel").keyEquivalent="\u{1b}"
        let form=NSView(frame:NSRect(x:0,y:0,width:300,height:72))
        let ip=NSTextField(frame:NSRect(x:0,y:40,width:300,height:26))
        let pin=NSTextField(frame:NSRect(x:0,y:6,width:300,height:26))
        ip.placeholderString="Host IP"
        pin.placeholderString="Room key"
        form.addSubview(ip);form.addSubview(pin)
        ip.nextKeyView=pin
        dialog.accessoryView=form;dialog.window.initialFirstResponder=ip
        alert=dialog
        dialog.beginSheetModal(for:window){ [weak self,weak dialog,weak window] answer in
            guard let self,let dialog,self.alert===dialog,let window else {return}
            self.alert=nil
            guard answer == .alertFirstButtonReturn else {self.leave();return}
            let key=pin.stringValue.filter{!$0.isWhitespace}
            guard let addr=Self.address(ip.stringValue.trimmingCharacters(in:.whitespacesAndNewlines),direct:key.count==24),
                  [16,24].contains(key.count),key.utf8.allSatisfy({(48...57).contains($0)}) else {
                self.stop("Use the host’s IPv4 address and matching LAN or online room key.");return
            }
            self.waiting(window,"Connecting to race","Waiting for the host to confirm the room key.")
            self.join(addr,key)
        }
    }

    private func dismiss() {
        if let sheet=alert?.window {
            alert=nil
            sheet.sheetParent?.endSheet(sheet,returnCode:.cancel)
        }
    }

    // Keep the transport usable without a window for local regression checks.
    private func host(_ configuration:Configuration,_ code:String,direct:Bool=false) {
        index=0
        guard configuration.valid else {stop("Choose a supported race distance.");return}
        settings=configuration
        let params=Self.parameters(code)
        params.acceptLocalOnly = !direct
        do {
            let server=try NWListener(using:params,on:Self.port)
            listener=server
            server.stateUpdateHandler={ [weak self,weak server] state in
                guard let self,let server,self.listener===server else {return}
                if case .failed = state {self.stop("Cannot host the race. Check local network access or close another hosted race.")}
            }
            server.newConnectionHandler={ [weak self,weak server] link in
                guard let self,let server,self.listener===server,self.peer==nil,
                      case let .hostPort(.ipv4(remote),_) = link.endpoint, Self.allowed(remote,direct:direct)
                else {link.cancel();return}
                self.attach(link)
            }
            server.start(queue:.main)
            armTimeout(120)
        } catch {stop("Cannot host a race on this network.")}
    }

    private func join(_ ip:IPv4Address,_ code:String) {
        index=1
        attach(NWConnection(host:.ipv4(ip),port:Self.port,using:Self.parameters(code)))
    }

    private func attach(_ link:NWConnection) {
        peer=link
        armTimeout(15)
        link.stateUpdateHandler={ [weak self,weak link] state in
            guard let self,let link,self.peer===link else {return}
            switch state {
            case .ready:
                self.listener?.cancel();self.listener=nil
                if let settings=self.settings {self.send(settings.packet,link)}
                self.read(link)
            case .failed(.tls) where !self.running:self.stop(Self.keyError)
            case .failed,.cancelled:self.lost()
            default:break
            }
        }
        link.start(queue:.main)
    }

    private func read(_ link:NWConnection) {
        link.receive(minimumIncompleteLength:12,maximumLength:12) { [weak self,weak link] data,_,end,error in
            guard let self,let link,self.peer===link else {return}
            guard error==nil,!end,let data,data.count==12 else {self.lost();return}
            self.deadline=ProcessInfo.processInfo.systemUptime+15
            if !self.running {
                guard let config=Configuration.unpack(data), self.index==1 || config==self.settings else {
                    self.stop("The race settings are incompatible. Use the same version of APEX Riviera.");return
                }
                if self.index==1 {self.send(data,link)}
                self.running=true
                self.local=Array(repeating:Sample(),count:Self.ahead)
                self.remote=self.local
                self.dismiss()
                let callback=self.ready;self.ready=nil
                callback?(config)
            } else {
                guard self.remote.count < 64, let sample=Sample.unpack(data,self.received) else {
                    self.stop("The network race lost synchronization.");return
                }
                self.received &+= 1
                self.remote.append(sample)
            }
            if self.peer===link {self.read(link)}
        }
    }

    private func send(_ data:Data,_ link:NWConnection) {
        link.send(content:data,completion:.contentProcessed{ [weak self,weak link] error in
            guard error != nil,let self,let link,self.peer===link else {return}
            self.lost()
        })
    }

    func requestPit() {if running {pendingPit.toggle()}}
    func poll(_ input:DriverInput) -> Frame? {
        guard running,!classified,let link=peer,!remote.isEmpty else {return nil}
        let data=Sample(input:input,pit:pendingPit).packet(sent)
        guard let control=Sample.unpack(data,sent) else {return nil}
        send(data,link);sent &+= 1;pendingPit=false
        local.append(control)
        let mine=local.removeFirst(),other=remote.removeFirst()
        let pair=index==0 ? [mine,other] : [other,mine]
        return Frame(inputs:pair.map(\.input),pits:pair.map(\.pit))
    }

    private func armTimeout(_ delay:Double) {
        deadline=ProcessInfo.processInfo.systemUptime+delay
        if timer != nil {return}
        let watch=Timer(timeInterval:1,repeats:true){[weak self] _ in
            guard let self,ProcessInfo.processInfo.systemUptime>self.deadline else {return}
            self.stop(self.running ? "The other driver stopped responding." : "The room timed out. Check the address, network permissions and room key.")
        }
        timer=watch
        RunLoop.main.add(watch,forMode:.common)
    }

    private func lost() {
        stop(running ? "The other driver left the race." : "Connection failed. Check the address, room key and network access.")
    }

    private func stop(_ reason:String) {
        let callback=stopped
        leave()
        callback?(reason)
    }

    /// The other Mac may be a display interval behind at the finish line.
    /// Keep the reliable stream open briefly to flush its last controls.
    func complete() {
        guard running,!classified,let link=peer else {return}
        classified=true;stopped=nil
        DispatchQueue.main.asyncAfter(deadline:.now()+1.5) { [weak self,weak link] in
            guard let self,let link,self.peer===link else {return}
            self.leave()
        }
    }

    func leave() {
        timer?.invalidate();timer=nil
        listener?.cancel();listener=nil
        peer?.cancel();peer=nil
        running=false;pendingPit=false;settings=nil;classified=false
        local.removeAll();remote.removeAll()
        sent=0;received=0;ready=nil;stopped=nil
        dismiss()
    }
}
