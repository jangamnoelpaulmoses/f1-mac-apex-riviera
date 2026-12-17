
// Compiled in the same file as RaceLink to keep test hooks out of the app.
extension RaceLink {
    fileprivate static func loopbackListener(_ parameters:NWParameters) throws -> NWListener {
        precondition(parameters.acceptLocalOnly == !direct)
        parameters.requiredInterfaceType = .loopback
        parameters.requiredLocalEndpoint = .hostPort(host:.ipv4(.loopback),port:Self.port)
        return try NWListener(using:parameters)
    }

    fileprivate func startTest(hosting:Bool, code:String, ready:@escaping (Configuration)->Void,
                               failed:@escaping (String)->Void) {
        self.ready=ready
        self.stopped=failed
        if hosting {host(config,code,direct:direct)} else {join(.loopback,code)}
    }

    fileprivate static var rejection:String {keyError}
    fileprivate static func protocolChecks(_ settings:Configuration) {
        precondition(Configuration.unpack(settings.packet)==settings)
        var old=settings.packet; old[3]=5
        precondition(Configuration.unpack(old)==nil)
        var invalid=settings.packet; invalid[10]=UInt8(Grid.count)
        precondition(Configuration.unpack(invalid)==nil)
    }
    fileprivate static func addressChecks() {
        // Parse literals only. Every actual connection below targets loopback.
        precondition(address("10.1.1.2") != nil && address("192.168.20.51") != nil)
        precondition(address("128.1.2.3") == nil && address("128.1.2.3",direct:true) != nil)
        for invalid in ["example.test","0.0.0.0","192.0.2.3","224.0.0.251","255.255.255.255","100.64.0.1"] {
            precondition(address(invalid,direct:true)==nil)
        }
    }
    fileprivate var testListenerReady:Bool {
        if case .ready = listener?.state {return true}
        return false
    }
    fileprivate var transport:NWConnection? {peer}
    fileprivate func verifyTLS() {
        guard let tls=peer?.metadata(definition:NWProtocolTLS.definition) as? NWProtocolTLS.Metadata else {
            fatalError("Missing TLS on race stream")
        }
        let suite=sec_protocol_metadata_get_negotiated_tls_ciphersuite(tls.securityProtocolMetadata)
        precondition(suite.rawValue==0x00a8)
        precondition(peer?.currentPath?.usesInterfaceType(.loopback)==true)
    }
}

let wrongKey=CommandLine.arguments.contains("--wrong-key")
let direct=CommandLine.arguments.contains("--direct")
RaceLink.addressChecks()
let code=(0..<(direct ? 6:4)).map{_ in String(format:"%04d",Int.random(in:0...9999))}.joined()
let badCode=(code.first=="0" ? "1":"0")+code.dropFirst()
let config=RaceLink.Configuration(circuit:direct ? 3:2,surface:3,daylight:3,compound:1,setup:2,laps:3,selection:Grid.count-1)
RaceLink.protocolChecks(config)
let peers=[RaceLink(),RaceLink()]
var connected=[false,false]
var client:NWConnection?

func fail(_ reason:String) {
    if wrongKey && !connected.contains(true) && reason==RaceLink.rejection {
        print("Passed rejection of mismatched room key before any driver connected")
        exit(0)
    }
    print("Unexpected disconnect \(reason), transport \(String(describing:client?.state))")
    exit(1)
}

func start(_ i:Int) {
    peers[i].startTest(hosting:i==0,code:i==1 && wrongKey ? badCode:code,ready:{ received in
        precondition(!wrongKey && !connected[i] && config==received && peers[i].index==i)
        peers[i].verifyTLS()
        connected[i]=true
    },failed:fail)
}

let races=peers.map { _ in Race(track:Track(config.circuit)) }
var weather=[Conditions(),Conditions()]
for i in races.indices {
    weather[i].reset(config.surface,races[i])
    races[i].selection=config.selection
    races[i].setup=config.setup
    races[i].compound=config.compound
    races[i].reset(2,config.laps)
}

// Compare both races after every tick even when one peer temporarily leads.
func sample(_ race:Race)->[Double] {
    var state=[race.time,race.wetness,race.yellow,race.safetyCar]
    for car in race.cars {
        state += [car.activeAero,car.overtake ? 1:0,car.d,car.x,car.v,car.vx,car.yaw,car.fuel,car.boost,car.rpm,Double(car.gear),
                  car.damage,car.wingDamage,car.engineDamage,car.penalty,car.pitTime,car.pitRequested ? 1:0]
        for tyre in car.tyres {
            state += [tyre.temperature,tyre.pressure,tyre.wear,tyre.brakeTemperature,tyre.load,tyre.compression]
        }
    }
    return state
}

func control(_ i:Int,_ n:Int)->DriverInput {
    guard n>=0 else {return DriverInput()}
    let lifting=(n+i*25)%290>237
    return DriverInput(gas:lifting ? 0.15 : 0.92,brake:lifting ? 0.43:0,
        steer:sin(Double(n+i*37)/57)*0.27,boost:n%110<20)
}

var ticks=[0,0], pending=[Int:[Double]]()
func advance(_ i:Int) {
    let n=ticks[i]/2
    guard n<1000, let frame=peers[i].poll(control(i,n)) else {return}
    let race=races[i]
    if n==40+i {peers[i].requestPit()}
    precondition(frame.pits == [n==45,n==46])
    for j in 0...1 {
        // Each peer queues its own sample behind the same four-frame lead.
        let expected=control(j,n-4),actual=frame.inputs[j]
        precondition(abs(expected.gas-actual.gas)<=1.0/8192 && abs(expected.brake-actual.brake)<=1.0/8192)
        precondition(abs(expected.steer-actual.steer)<=1.0/4096 && expected.boost==actual.boost)
        if frame.pits[j] {race.requestPit(j)}
    }
    for _ in 0..<2 {
        weather[i].tick(config.surface,race)
        race.tick(1.0/120,frame.inputs)
        ticks[i]+=1
        let state=sample(race)
        if let other=pending.removeValue(forKey:ticks[i]) {
            precondition(other==state,"Physics diverged at tick \(ticks[i])")
        } else {pending[ticks[i]]=state}
    }
}

start(0)
let pump=Timer(timeInterval:0.002,repeats:true){timer in
    if client==nil && peers[0].testListenerReady {
        start(1)
        client=peers[1].transport
    }
    guard connected.allSatisfy({$0}) else {return}
    advance(0)
    advance(1)
    if ticks==[2000,2000] {
        timer.invalidate()
        precondition(pending.isEmpty && races[0].track.displaced==races[1].track.displaced)
        precondition(races[0].track.displaced.contains{$0>0})
        print("Passed \(direct ? "direct IP":"LAN") encrypted loopback, 1000 control pairs, both pit requests, 2000 matching physics ticks and dynamic weather")
        peers[0].complete()
        DispatchQueue.main.asyncAfter(deadline:.now()+0.25){peers[1].complete()}
        DispatchQueue.main.asyncAfter(deadline:.now()+1.8){
            precondition(peers.allSatisfy{$0.transport==nil})
            print("Passed staggered shutdown")
            exit(0)
        }
    }
}
RunLoop.main.add(pump,forMode:.common)
DispatchQueue.main.asyncAfter(deadline:.now()+12){print("Loopback timeout at \(ticks)");exit(2)}
RunLoop.main.run()
