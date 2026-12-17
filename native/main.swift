import AppKit
import MetalKit
import CoreText

let args = CommandLine.arguments
func option(_ s: String) -> String? {
    guard let i = args.firstIndex(of:s), i+1 < args.count else {return nil}
    return args[i+1]
}
let testing = args.contains("--bench") || args.contains("--capture")
let backgroundTest = testing && args.contains("--background")
let defaults = UserDefaults.standard
// Keep the previous installation independent, including when both apps are open.
// Import only game settings once, before constructing Career or Game.
if !testing && !defaults.bool(forKey:"imported22") {
    var known:Set<String>=["driverCareer.v1","camera","motion","muted","telemetry","quality",
                           "aero","compound","laps"]
    let grid=defaults.persistentDomain(forName:"local.riviera.apex.grid26")
    if grid != nil {known.formUnion(["visited22","surface","selection","daylight","venue","response"])}
    let legacy=grid ?? defaults.persistentDomain(forName:"local.riviera.apex.monza") ?? defaults.persistentDomain(forName:"local.riviera.apex") ?? [:]
    for (key,value) in legacy
        where known.contains(key) || key.hasPrefix("record2-") {
        if defaults.object(forKey:key)==nil {defaults.set(value,forKey:key)}
    }
    defaults.set(true,forKey:"imported22")
}

final class RaceWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class Game: NSView {
    var track = Track()
    let input = GameInput()
    var race: Race
    let renderer: Renderer
    lazy var sound = Sound(length:track.length)
    let hud = CALayer(), strip = CALayer(), stats = CATextLayer()
    let overlay = MenuOverlay()
    var panels = [RaceHUD]()
    var link: CADisplayLink?
    var players = 0, mode = "home", camera = 0, selection = 0, laps = 3, quality = 0
    var muted = false, telemetry = false, best = 0.0
    var surface = 1, motion = true, cleanView = false
    var event="solo",circuit=0,roundIndex=0,setup=0,compound=0,daylight=0,networkIndex=0
    var qualifying=false,gridSlot=9,points=[Int](repeating:0,count:Grid.count)
    var replayPaused=false,replayProgress=0.0
    let career=DriverCareer()
    private let photography=Photography()
    var careerEntry:DriverCareer.Entry?
    private let session=RaceLink()
    private var pendingInputs:[DriverInput]?
    private var tape=ReplayBuffer(),conditions=Conditions()
    private var replayClock=0.0, raceCamera=0, resumeWorldTime=0.0
    private var radioCaution=0,radioLap=1,radioDamage=false,radioWear=false,radioRain=false
    private var announcedPit=false, lastPlace=0, sessionTicks=0
    private var originalConfig:RaceLink.Configuration?
    private var recordKey:String {"record2-\(circuit)-\(surface)"}
    private var connected:Bool {event=="network" && (mode=="race" || mode=="paused")}
    private var driver:Int {event=="network" ? networkIndex:0}
    private func applyEffects() {
        if players==0 {conditions.reset(surface,race)}
        renderer.daylight=daylight
        renderer.wetness=conditions.film
        renderer.motionBlur = motion ? 1 : 0
    }
    private func loadCircuit(_ id:Int){
        guard (0..<4).contains(id) else {return}
        if track.circuit != id {
            let venue=Track(id)
            do {try renderer.setTrack(venue)}
            catch {if !testing {NSAlert(error:error).runModal()};return}
            track=venue;race=Race(track:track);circuit=id
            if !testing {sound.length=track.length}
            for p in panels {p.replaceTrack(track)}
        }
        window?.title="APEX  •  "+["Riviera","Mont Azure","Cap Soleil","Monza"][circuit]+" Grand Prix"
        best=defaults.double(forKey:recordKey)
        conditions.reset(surface,race);applyEffects()
    }
    private var configuration:RaceLink.Configuration {
        .init(circuit:circuit,surface:surface,daylight:daylight,compound:compound,setup:setup,laps:laps,selection:selection)
    }
    private func configure(_ c:RaceLink.Configuration){
        surface=c.surface;daylight=c.daylight;compound=c.compound;setup=c.setup
        laps=c.laps;selection=c.selection;loadCircuit(c.circuit)
    }
    private func multiplayer(){
        guard let window,players==0 else {return}
        session.open(window:window,configuration:configuration,ready:{[weak self] config in
            guard let self else {return}
            self.originalConfig=self.configuration
            self.configure(config)
            self.event="network";self.networkIndex=self.session.index
            self.qualifying=false;self.gridSlot=9;self.start(1)
        },stopped:{[weak self] reason in
            guard let self else {return}
            if self.event=="network" && self.players>0 {self.command("home")}
            if !reason.isEmpty {let alert=NSAlert();alert.messageText="Race disconnected"; alert.informativeText=reason;alert.runModal()}
        })
    }
    private func openCareer(){
        guard !testing else {return}
        if mode != "home" {command("home")}
        career.present(on:window) { [weak self] entry in
            guard let self else {return}
            self.originalConfig=self.configuration
            self.careerEntry=entry;self.event="championship"
            self.roundIndex=entry.roundIndex;self.points=entry.points
            self.selection=entry.livery;self.surface=entry.weather
            self.qualifying=true;self.gridSlot=9
            self.loadCircuit(self.roundIndex);self.start(1)
        }
    }
    var parentPage = "home"
    private var t = 0.0, last = 0.0, accumulator = 0.0, countdown = 0.0, refresh = 120.0
    private var budgetScale = 1.0, actualScale = 1.0, nextSample = 0.0
    private var metrics = [Double](), costs = [Double]()
    private var presentations = [Double]()
    private var lastCornerDistance: Double?
    private var cornerSteps=0, repeatedSteps=0
    private var testRestarted=false
    private var currentFPS = 0.0, currentGPU = 0.0, lights = 0
    private let transition = CALayer()
    private var restartTime: Double?
    private var overload = 0, spare = 0
    private var frameID = 0, startTime = 0.0, ticks = 0, lastResize = 0.0
    var active: Bool { players>0 && mode=="race" }
    override var acceptsFirstResponder: Bool {true}
    override var isFlipped: Bool {false}
    override var isOpaque: Bool {true}

    init(size: CGSize) throws {
        race = Race(track:track)
        renderer = try Renderer(track)
        super.init(frame:NSRect(origin:.zero,size:size))
        wantsLayer = true
        layer!.backgroundColor = NSColor.black.cgColor
        layer!.addSublayer(renderer.layer)
        hud.isGeometryFlipped = true
        layer!.addSublayer(hud)
        for i in 0..<2 {
            let panel = RaceHUD(track:track,index:i)
            hud.addSublayer(panel);panels.append(panel)
        }
        strip.backgroundColor = NSColor.black.cgColor
        hud.addSublayer(strip)
        overlay.game = self;overlay.frame = bounds;overlay.wantsLayer = true
        overlay.autoresizingMask = [.width,.height]
        addSubview(overlay)
        stats.font = NSFont.monospacedDigitSystemFont(ofSize:14,weight:.bold)
        stats.fontSize = 14;stats.alignmentMode = .center
        stats.backgroundColor = NSColor.black.withAlphaComponent(0.76).cgColor
        stats.foregroundColor = NSColor.white.cgColor
        stats.cornerRadius = 4
        layer!.addSublayer(stats)
        transition.backgroundColor = NSColor.black.cgColor
        transition.opacity=0;transition.zPosition=100
        layer!.addSublayer(transition)
        defaults.register(defaults:["surface":1, "motion":true])
        surface = max(0,min(3,defaults.integer(forKey:"surface")))
        motion = defaults.bool(forKey:"motion")
        muted = defaults.bool(forKey:"muted")
        telemetry = defaults.bool(forKey:"telemetry")
        quality = defaults.integer(forKey:"quality") % 3
        selection = max(0,defaults.integer(forKey:"selection")) % Grid.count
        input.response = testing ? 0:max(0,min(2,defaults.integer(forKey:"response")))
        daylight=max(0,min(3,defaults.integer(forKey:"daylight")))
        setup=max(0,min(2,defaults.integer(forKey:"aero")))
        compound=max(0,min(3,defaults.integer(forKey:"compound")))
        let savedLaps=defaults.integer(forKey:"laps")
        if [1,3,5].contains(savedLaps){laps=savedLaps}
        if !testing && (args.contains("--monza") || !defaults.bool(forKey:"visited22")) {
            surface=0;daylight=1;loadCircuit(3)
            defaults.set(surface,forKey:"surface"); defaults.set(daylight,forKey:"daylight")
            defaults.set(circuit,forKey:"venue"); defaults.set(true,forKey:"visited22")
        } else if !testing {loadCircuit(max(0,min(3,defaults.integer(forKey:"venue"))))}
        camera = defaults.integer(forKey:"camera") % 4
        input.onCommand = { [weak self] command in self?.command(command) }
        renderer.onPresent = { [weak self] stamp in
            if stamp > 0 {
                self?.metrics.append(stamp)
                if testing { self?.presentations.append(stamp) }
            }
        }
        if testing {
            quality = Int(option("--quality") ?? "0") ?? 0
            camera = Int(option("--camera") ?? "0") ?? 0
            surface = max(0,min(3,Int(option("--surface") ?? "1") ?? 1))
            daylight = max(0,min(3,Int(option("--light") ?? "0") ?? 0))
            laps = max(1,min(5,Int(option("--laps") ?? "3") ?? 3))
            setup=0;compound=0
            loadCircuit(Int(option("--circuit") ?? "0") ?? 0)
            motion = !args.contains("--still")
            muted = true;telemetry = false;selection = max(0,min(Grid.count-1,Int(option("--driver") ?? "") ?? 0))
            if let n = Int(option("--players") ?? ""), (1...2).contains(n) {
                event=option("--event") ?? (n==2 ? "split":"solo")
                qualifying=event=="weekend"
                start(n)
                if !args.contains("--lights") {countdown = -3}
                if let d = Double(option("--distance") ?? "") {
                    for car in race.cars {car.d += d+66}
                }
            }
            if args.contains("--pit") {race.requestPit(0)}
            if args.contains("--setup") {command("setupPage")}
            if args.contains("--settings") {command("settings")}
            if args.contains("--drivers") {command("drivers")}
        }
        applyEffects()
        changeScale()
        refreshLayout()
    }
    required init?(coder:NSCoder){nil}
    func run() {
        refresh = Double(window?.screen?.maximumFramesPerSecond ?? 120)
        if refresh < 30 {refresh = 120}
        link = displayLink(target:self,selector:#selector(frame(_:)))
        let rate = Float(min(120,refresh))
        link!.preferredFrameRateRange = CAFrameRateRange(minimum:min(60,rate),maximum:rate,preferred:rate)
        link!.add(to:.main,forMode:.common)
        if testing {NSLog("Screen %@, requested %.0f Hz, %@",NSStringFromSize(bounds.size),Double(rate),renderer.gpu.name)}
    }
    override func layout() {
        super.layout()
        if !panels.isEmpty {changeScale();refreshLayout()}
    }
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        changeScale();refreshLayout()
    }
    func changeScale() {
        let px = convertToBacking(bounds).size
        let pixels = max(1,px.width*px.height)
        // Start at dual UHD for the measured high-bandwidth configuration.
        // Reduce resolution only if frame timing indicates sustained load.
        let maxChip = renderer.gpu.name.contains("Max") || renderer.gpu.name.contains("Ultra")
        let target = players==0 ? 16_600_000.0 : (players==1 ? (maxChip ? 16_600_000.0:12_000_000.0) : (maxChip ? 13_600_000.0:9_000_000.0))
        // Reserve bandwidth before the lights go out. Changing drawable
        // dimensions in mid-corner can cost multiple display intervals.
        let heavy=surface>=2 || daylight==2 || daylight==3
        let onboard = camera==2 || camera==1
        let lightScale:Double=players==2 ? 0.84:(onboard ? 0.81:0.94)
        let allowance:Double=players==0 ? 1:heavy ? (players==2 ? 0.73:(onboard ? 0.68:0.76)):lightScale
        overload=0;spare=0
        let trees:Double=circuit==3 && players>0 ? 0.77:1
        budgetScale = min(1,sqrt(target*allowance*trees/pixels))
        actualScale = quality==0 ? budgetScale : quality==1 ? 1 : min(1,sqrt(4100000.0/pixels))
        applyScale()
    }
    private func applyScale() {
        let s = convertToBacking(bounds).size
        let w = 2 * max(1,Int((s.width * actualScale)/2))
        let h = max(2,Int(s.height*actualScale))
        CATransaction.begin();CATransaction.setDisableActions(true)
        renderer.layer.frame = bounds
        renderer.layer.drawableSize = CGSize(width:w,height:h)
        CATransaction.commit()
        lastResize = CACurrentMediaTime()
    }
    func refreshLayout() {
        CATransaction.begin();CATransaction.setDisableActions(true)
        let backing = window?.backingScaleFactor ?? 1
        transition.frame = bounds
        hud.frame = bounds;hud.isHidden = players==0 || mode=="finish" || mode=="replay"
        let w = bounds.width/CGFloat(max(players,1))
        strip.frame = CGRect(x:w-1.5,y:0,width:3,height:bounds.height);strip.isHidden = players != 2
        for (i,p) in panels.enumerated() {
            p.frame = CGRect(x:CGFloat(i)*w,y:0,width:w,height:bounds.height)
            p.contentsScale = backing;p.isHidden = i>=players || (cleanView && active)
        }
        stats.contentsScale = backing
        stats.frame = CGRect(x:bounds.midX-122,y:bounds.height-29,width:244,height:21)
        stats.isHidden = !telemetry || (cleanView && (active || mode=="replay"))
        overlay.isHidden = mode=="race" || (cleanView && mode=="replay")
        overlay.needsDisplay = true
        CATransaction.commit()
    }
    private func page(_ name: String) {
        if mode=="paused" && name=="race" && !connected {last=0}
        mode = name;overlay.resetSelection()
        refreshLayout()
        if !testing {NSCursor.setHiddenUntilMouseMoves(active)}
        if !active {input.clear();if players>0 && !testing {sound.update(race.cars,false,0)}}
    }
    private func start(_ n: Int) {
        if mode=="replay"{leaveReplay()}
        players=n
        renderer.focusCar=driver
        renderer.replay=nil;renderer.resetHistory();renderer.reaction=0
        race.selection=selection;race.setup=setup;race.compound=compound;race.gridPosition=gridSlot
        race.timeTrial = qualifying || event=="trial"
        conditions.reset(surface,race)
        race.reset(event=="network" ? 2:n, qualifying ? 1:laps)
        if race.timeTrial {
            let c=race.cars[0]
            c.d=0;c.x=0;c.v=min(68,race.speedLimit(0)*0.88);c.gear=5
            c.wheelSpeed=SIMD4(repeating:c.v/0.36)
        }
        input.clear()
        if !testing {sound.stopRadio()}
        radioCaution=0;radioLap=1;radioDamage=false;radioWear=false;radioRain=track.rain>0.3
        lastPlace=0;announcedPit=false;sessionTicks=0;pendingInputs=nil
        tape.clear();tape.record(race,conditions,0)
        applyEffects()
        countdown = 3.5;accumulator = 0;lights = 0
        changeScale();page("race")
        if !testing && !muted {sound.update(race.cars,true,0)}
    }
    // Hide the discontinuity between a crash and the starting grid. Keep the
    // selected camera and avoid showing a frame from the previous race.
    private func restart(_ now: Double) {
        guard let begin=restartTime else {return}
        let age=now-begin
        CATransaction.begin();CATransaction.setDisableActions(true)
        if age<0.11 {
            transition.opacity=Float(min(1,age/0.085))
        } else {
            restartTime=nil
            start(players)
            if testing {
                let pose = race.cars[0].sample(0)
                NSLog("Restart at %.2f m, offset %.2f m, impact %.2f, yaw %.2f, camera %d",pose.d,pose.x,pose.impact,pose.yaw,camera)
            }
            transition.opacity=0
            let fade=CABasicAnimation(keyPath:"opacity")
            fade.fromValue=1;fade.toValue=0;fade.duration=0.24;fade.beginTime=CACurrentMediaTime()+0.075
            fade.fillMode = .backwards
            transition.add(fade,forKey:"restart")
        }
        CATransaction.commit()
    }
    func resign() {input.clear();if active && !testing {page("paused")}}
    func command(_ action: String) {
        if photography.command(action) || career.command(action){return}
        if action=="hud" {
            if active || mode=="replay" {cleanView.toggle();refreshLayout()}
            return
        }
        if mode=="replay" {
            switch action {
            case "back","home":
                leaveReplay()
                if action=="back" {return}
            case "replayPause","pause","space":
                replayPaused.toggle();overlay.needsDisplay=true;return
            case "left","right","replayBack","replayForward":
                replayClock=max(0,min(tape.duration,replayClock+((action=="left" || action=="replayBack") ? -5:5)))
                renderer.resetHistory();playReplay(0);return
            case "camera": camera=(camera+1)%5;overlay.needsDisplay=true;return
            case "restart":return
            default:break
            }
        }
        switch action {
        case "drivers": if mode=="home" {page("drivers")}
        case "pick": if mode=="drivers" {selection=overlay.highlightedDriver;page("home")}
        case "photo":
            if mode=="drivers" || mode=="home" {
                photography.show(mode=="drivers" ? overlay.highlightedDriver:selection,in:self)
            }
            return
        case "response":
            input.response=(input.response+1)%3
            input.clear()
            if !testing {defaults.set(input.response,forKey:"response")}
        case "career":openCareer()
        case "network":multiplayer()
        case "solo","split","trial","weekend","championship":
            guard players==0 else {return}
            event=action;gridSlot=9;roundIndex=0
            points=Array(repeating:0,count:Grid.count)
            qualifying=event=="weekend"
            if event=="championship"{originalConfig=configuration;loadCircuit(0)}
            start(event=="split" ? 2:1)
        case "advance":
            guard mode=="finish" else {return}
            if qualifying {qualifying=false;start(1)}
            else if careerEntry != nil {openCareer()}
            else if event=="championship" && roundIndex<3 {
                roundIndex+=1;gridSlot=9;loadCircuit(roundIndex);start(1)
            }
        case "replay":
            guard mode=="finish",tape.duration>0 else {return}
            replayClock=0;replayProgress=0;replayPaused=false;raceCamera=camera
            resumeWorldTime=t;camera=4;renderer.resetHistory();page("replay");playReplay(0)
        case "pit","pit2":
            guard active,!race.timeTrial else {return}
            if event=="network" {session.requestPit();return}
            let i=action=="pit" ? 0:1
            guard i<players else {return}
            race.requestPit(i)
            if race.cars[i].pitRequested {say(circuit==3 ? "Box this lap. Stay right on pit entry.":"Box this lap. Stay left on pit entry.")}
        case "circuit": if players==0 {loadCircuit((circuit+1)%4)}
        case "setup": if players==0 {setup=(setup+1)%3}
        case "daylight": if players==0 {daylight=(daylight+1)%4;applyEffects();renderer.resetHistory()}
        case "compound": if players==0 {compound=(compound+1)%4}
        case "restart":
            guard event != "network",!(event=="championship" && mode=="finish" && !qualifying) else {return}
            if players>0 && restartTime==nil {
                transition.removeAnimation(forKey:"restart")
                restartTime=CACurrentMediaTime()
            }
        case "home":
            restartTime=nil;transition.opacity=0;transition.removeAnimation(forKey:"restart")
            if players>0 && !testing {sound.update(race.cars,false,0)}
            if event=="network" {session.leave()}
            networkIndex=0;event="solo";careerEntry=nil;qualifying=false;gridSlot=9
            players=0;lights=0;tape.clear()
            renderer.focusCar=0;renderer.reaction=0;renderer.resetHistory()
            if let original=originalConfig {originalConfig=nil;configure(original)}
            race.timeTrial=false;race.gridPosition=9
            race.reset(1,laps);applyEffects();changeScale();page("home")
        case "pause":
            if mode=="race" {page("paused")} else if mode=="paused" {page("race")}
        case "surface": if players==0 {surface=(surface+1)%4;applyEffects();renderer.resetHistory();best=defaults.double(forKey:recordKey)}
        case "motion": motion.toggle();applyEffects()
        case "camera": camera = (camera+1)%4
        case "audio": muted.toggle()
        case "fullscreen": window?.toggleFullScreen(nil)
        case "controls","settings","setupPage": parentPage=mode;page(action)
        case "back":
            if mode=="drivers" {page("home")}
            else if mode=="settings" || mode=="controls" || mode=="setupPage" {page(parentPage)}
            else if mode=="race" || mode=="paused" {command("pause")}
            else if mode=="finish" {command("home")}
        case "quit": NSApp.terminate(nil)
        case "laps": laps = [1:3,3:5,5:1][laps] ?? 3
        case "quality": quality = (quality+1)%3;changeScale()
        case "stats": telemetry.toggle();if telemetry {cleanView=false};refreshLayout()
        case "prev": selection = (selection+Grid.count-1)%Grid.count
        case "next": selection = (selection+1)%Grid.count
        case "space": if !active {overlay.navigate("select")};return
        case "select","left","right","up","down":
            if mode != "race" {overlay.navigate(action)}
            return
        default: return
        }
        if !testing {
            defaults.set(muted,forKey:"muted");defaults.set(telemetry,forKey:"telemetry")
            defaults.set(quality,forKey:"quality");defaults.set(motion,forKey:"motion")
            if mode != "replay" {defaults.set(camera,forKey:"camera")}
            if originalConfig==nil {
                defaults.set(surface,forKey:"surface");defaults.set(selection,forKey:"selection")
                defaults.set(circuit,forKey:"venue");defaults.set(daylight,forKey:"daylight")
                defaults.set(setup,forKey:"aero");defaults.set(compound,forKey:"compound");defaults.set(laps,forKey:"laps")
            }
        }
        overlay.needsDisplay = true
    }
    override func keyDown(with event: NSEvent) {
        input.key(event.keyCode,true)
        if event.isARepeat { return }
        let actions: [UInt16:String] = [53:"back",35:"pause",8:"camera",46:"audio",3:"fullscreen",15:"restart",36:"select",49:"space",11:"pit",38:"pit2",123:"left",124:"right",125:"down",126:"up",17:"stats",4:"hud",5:"photo"]
        if let a = actions[event.keyCode] {command(a)}
    }
    override func keyUp(with event:NSEvent){input.key(event.keyCode,false)}
    override func flagsChanged(with event:NSEvent){
        if event.keyCode==56 || event.keyCode==60 {
            let mask: UInt = event.keyCode==56 ? 0x2 : 0x4
            input.key(event.keyCode,event.modifierFlags.rawValue & mask != 0)
        }
    }
    private func simulate(_ dt: Double) {
        let old = countdown
        countdown -= dt
        let lampCount = countdown>0 ? min(5,max(0,Int((3.62-countdown)/0.61))) : 0
        if lights != lampCount {
            lights = lampCount
            if !muted {sound.beep(lights==0)}
        }
        if countdown>0 {return}
        let step = 1.0/120.0
        accumulator += max(0,dt-max(0,old))
        let speeds=SIMD2(race.cars[driver].v,race.cars[1].v)
        var inputs = input.read(players:players,elapsed:dt,speeds:speeds)
        if testing && args.contains("--drive") {
            for i in inputs.indices {
                let car=race.cars[i]
                inputs[i].gas = car.v < race.speedLimit(car.d)*0.93 ? 1:0
                inputs[i].brake = car.v > race.speedLimit(car.d)*0.97 ? 0.7:0
                inputs[i].steer = max(-1,min(1,track.bend(car.d+4)*car.v*car.v*0.014-car.x*0.17))
            }
        }
        if testing && args.contains("--crash-test") && !testRestarted {
            inputs[0]=DriverInput(gas:1,steer:race.time>2.1 ? 1:0)
        }
        if event=="network" {
            accumulator=min(0.08,accumulator)
            while accumulator>=step {
                if let next=pendingInputs {
                    tick(next)
                    pendingInputs=nil
                } else {
                    guard let f=session.poll(active ? inputs[0]:DriverInput()) else {break}
                    for i in f.pits.indices where f.pits[i] {race.requestPit(i)}
                    tick(f.inputs)
                    pendingInputs=f.inputs
                }
                accumulator-=step
                if race.cars[0].finish>0 && race.cars[1].finish>0 {break}
            }
        } else {
            while accumulator>=step {tick(inputs);accumulator-=step}
        }
        if !testing {commentary()}
        renderer.wetness=conditions.film
        for car in race.cars[driver..<(driver+players)] where car.bestLap>0 && (best==0 || car.bestLap<best) {
            best=car.bestLap
            if !testing {defaults.set(best,forKey:recordKey)}
        }
        if race.cars.prefix(event=="network" ? 2:players).allSatisfy({$0.finish>0}) {finish()}
    }
    private func say(_ message:String,urgent:Bool=false) {
        guard active,!testing,!muted else {return}
        sound.radio(message,urgent:urgent)
    }

    private func commentary(){
        let c=race.cars[driver]
        let alert=race.safetyCar>0 ? 2:race.yellow>0 ? 1:0
        if alert != radioCaution {
            if alert==2 {say("Virtual safety car. Reduce speed.",urgent:true)}
            else if alert==1 {say("Yellow flag. Watch for debris.",urgent:true)}
            else {say("Green flag. Back to racing.")}
            radioCaution=alert
        }
        if !radioRain && track.rain>0.41 {radioRain=true;say("Rain is moving in. Watch the braking zones.")}
        if radioRain && track.rain<0.15 {radioRain=false;say("Rain easing. Stay on the drying line.")}
        if c.inPit && !announcedPit {announcedPit=true;say("Pit limiter on. Stop at the box.")}
        if !c.inPit && announcedPit {
            radioDamage=false;radioWear=false;announcedPit=false
            say("You're clear. Bring the tyres up to temperature.")
        }
        if !c.inPit && !radioDamage && (c.wingDamage>0.43 || c.damage>0.42 || c.puncture) {
            radioDamage=true;say(c.puncture ? "Puncture. Box this lap.":"Damage confirmed. Box for repairs.",urgent:true)
        } else if c.wear>0.63 && !radioWear {radioWear=true;say("Tyre wear is high. Consider a stop.")}
        if c.lap>radioLap {
            radioLap=c.lap
            if c.lap==race.laps {say("Final lap. Make it count.")}
        }
    }
    private func tick(_ controls:[DriverInput]){
        conditions.tick(surface,race)
        race.tick(1.0/120,controls)
        sessionTicks+=1;ticks+=1
        let c=race.cars[driver]
        let passed=lastPlace>c.place && lastPlace>0 && sessionTicks>270
        renderer.reaction=max(renderer.reaction-0.006,passed ? 1:Float(c.impact))
        lastPlace=c.place
        tape.record(race,conditions,renderer.reaction)
    }
    private func finish(){
        guard active || connected else {return}
        if qualifying {
            gridSlot=qualify(race,lap:race.cars[0].bestLap)
        } else if event=="championship" {
            let payout=[25,18,15,12,10,8,6,4,2,1]
            for c in race.cars where (1...payout.count).contains(c.place) {points[c.i]+=payout[c.place-1]}
            if let entry=careerEntry,!testing {
                career.record(entry,place:race.cars[0].place,points:points,places:race.cars.map{$0.place})
            }
        }
        page("finish")
        if event=="network" {session.complete()}
        if testing {
            NSLog("Finished %@, qualifying %d, grid %d, points %d, replay %.2f s",event,qualifying ? 1:0,gridSlot,points[0],tape.duration)
            if args.contains("--replay") {command("replay")}
        }
    }
    private var playbackCars=(0..<Grid.count).map(Car.init)
    private func playReplay(_ dt:Double){
        guard mode=="replay" else {return}
        if !replayPaused {
            replayClock+=dt
            if replayClock>=tape.duration {replayClock=0;renderer.resetHistory()}
        }
        replayProgress=replayClock/max(0.01,tape.duration)
        overlay.updateReplayProgress(replayProgress)
        guard let s=tape.position(replayClock) else {return}
        renderer.replay=s.cars;renderer.replayWater=s.water;renderer.replaySeconds=s.time;renderer.replayFlags=s.flags
        renderer.wetness=s.weather.film;renderer.reaction=s.reaction;track.rain=s.weather.rain
        t=resumeWorldTime-race.time+s.time
        if !testing {
            for r in s.cars {
                let c=playbackCars[r.i]
                c.d=r.d;c.x=r.x;c.v=r.v;c.rpm=r.rpm;c.turn=r.turn;c.yaw=r.yaw
                c.impact=r.impact;c.gear=r.gear;c.curb=r.curb;c.braking=r.braking;c.brake=r.braking ? 1:0
                c.throttle=r.braking ? 0:0.8;c.boosting=r.boostBlend>0.5
            }
            var field=playbackCars
            if driver != 0 {field.swapAt(0,driver)}
            sound.update(field,!muted && !replayPaused,dt,camera:camera,wetness:s.weather.water,solo:race.timeTrial,rain:track.rain)
        }
    }
    private func leaveReplay(){
        t=resumeWorldTime;camera=raceCamera
        renderer.replay=nil;renderer.replayWater=nil;renderer.replaySeconds=nil;renderer.replayFlags=nil
        renderer.resetHistory();renderer.reaction=0;track.rain=conditions.rain
        applyEffects();page("finish")
    }
    private func sample(_ now: Double) {
        guard now>=nextSample else {return}
        let points = metrics.sorted()
        let duration = (points.last ?? 0) - (points.first ?? 0)
        if duration>0.1 {currentFPS = Double(points.count-1)/duration} else if points.isEmpty {currentFPS=0}
        if costs.count>0 {currentGPU = costs.reduce(0,+)/Double(costs.count)}
        let s = renderer.lastSize
        if testing && frameID>2 {NSLog("present %.2f fps  GPU %.2f ms  %.0fx%.0f  ticks %d  distance %.0f m",currentFPS,currentGPU,s.width,s.height,ticks,race.cars[0].d)}
        if telemetry {
            CATransaction.begin();CATransaction.setDisableActions(true)
            stats.string = String(format:"%.0f FPS   %.1f ms   %.0f × %.0f",currentFPS,currentGPU,s.width,s.height)
            CATransaction.commit()
        }
        if quality==0 && active && now-lastResize>1.3 && duration>0.3 {
            let old = actualScale
            let goal = 1000/min(120,refresh)
            // Replacing a full-size drawable pool mid-corner creates its own
            // hitch. Wait for sustained load and favour straights for recovery.
            let fpsTarget = min(120,refresh)
            // One very expensive frame (a Space switch or a cold shader)
            // should not lower the image quality for the next ten seconds.
            let sorted = costs.sorted()
            let gpu = sorted.isEmpty ? currentGPU:sorted[(sorted.count*3)/4]
            let busy = gpu>goal*0.94 || (currentFPS<fpsTarget*0.92 && gpu>goal*0.72)
            overload = busy ? overload+1:0
            spare = gpu<goal*0.69 && currentFPS>fpsTarget*0.96 ? spare+1:0
            let turning = race.cars.prefix(players).contains {
                abs(track.bend($0.d+6))*$0.v>0.20 || abs($0.turn)>0.35
            }
            if (gpu>goal*1.16 && currentFPS<fpsTarget*0.94) || overload >= (turning ? 3:2) {
                let step = gpu>goal*2.0 ? 0.63:0.81
                actualScale = min(old,max(0.55,old*max(step,min(0.91,sqrt(goal*0.79/max(0.01,gpu))))))
            } else if spare>=4 && !turning {
                actualScale = min(budgetScale,old+0.075)
            }
            if actualScale != old {overload=0;spare=0;applyScale()}
        }
        metrics.removeAll(keepingCapacity:true);costs.removeAll(keepingCapacity:true)
        nextSample = now+0.91
    }
    @objc func frame(_ sender: CADisplayLink) {
        autoreleasepool {
            if photography.superview != nil && !testing {last=0;return}
            let now = CACurrentMediaTime()
            if startTime==0 {startTime=now}
            // Follow display deadlines, not the variable wake-up time of AppKit.
            let deadline = sender.targetTimestamp>0 ? sender.targetTimestamp:now
            if deadline<=last {return}
            if !active && !connected && mode != "replay" {
                let focused = testing || window?.isKeyWindow == true
                let fps:Double = !focused ? 5:mode=="paused" ? 30:60
                if deadline-last < 1/fps-0.001 {return}
            }
            let dt = last==0 ? 0:min(0.08,deadline-last)
            last = deadline
            restart(now)
            if active || connected || players==0 { t += dt }
            if active || connected {simulate(dt)} else if mode=="replay" {playReplay(dt)}
            if testing && active {
                let subject=race.cars[0].sample(min(1,accumulator*120))
                if subject.v>15 && abs(track.bend(subject.d))>0.008,let last=lastCornerDistance {
                    cornerSteps+=1
                    if abs(subject.d-last)<0.001 {repeatedSteps+=1}
                }
                lastCornerDistance=subject.d
                if args.contains("--crash-test") && !testRestarted && abs(subject.x)>10 && subject.impact>0.15 {
                    testRestarted=true
                    NSLog("Impact %.2f, offset %.2f m, camera %d",subject.impact,subject.x,camera)
                    command("restart")
                }
            }
            if !testing && players>0 {
                var field=race.cars
                if driver != 0 {field.swapAt(0,driver)}
                if mode != "replay" {
                    sound.update(field,active && !muted,dt,camera:camera,wetness:race.wetness,solo:race.timeTrial,rain:track.rain)
                }
                input.feedback(field,players:players,active:active)
            }
            if players>0 {
                for i in 0..<players {panels[i].update(race:race,countdown:countdown,players:players,best:best,event:careerEntry == nil ? event:"career",qualifying:qualifying,roundIndex:roundIndex,driverIndex:event=="network" ? networkIndex:nil,selection:selection)}
            }
            if let loc = option("--capture"), frameID==12 {
                renderer.captureURL = URL(fileURLWithPath:loc)
                overlay.capture(loc)
            }
            let playback=mode=="replay"
            let moving=active || connected || (playback && !replayPaused)
            renderer.render(race:race,players:playback ? 1:players,camera:camera,selection:selection,time:t,dt:moving ? dt:0,lights:lights,aa:quality != 2,fraction:min(1,accumulator*120))
            frameID += 1
            costs.append(renderer.gpuTime);sample(now)
            if testing && now-startTime > (Double(option("--seconds") ?? "4.2") ?? 4.2) && frameID>20 {
                sender.invalidate()
                if cornerSteps>0 {NSLog("Corner steps %d, repeated positions %d",cornerSteps,repeatedSteps)}
                let times = presentations.sorted()
                if let first = times.first, let final = times.last, final > first {
                    let fps = Double(times.count-1)/(final-first)
                    let slow = zip(times.dropFirst(),times).filter { $0-$1 > 1.5/min(refresh,120) }.count
                    NSLog("Summary %d frames in %.3f s, %.2f fps, %d long intervals, %.1f m",times.count,final-first,fps,slow,race.cars[0].d)
                }
                NSApp.terminate(nil)
            }
        }
    }
}

final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var win: RaceWindow!
    var game: Game!
    func applicationDidFinishLaunching(_ notification: Notification) {
        let base = Bundle.main.resourceURL!
        for name in ["Display.ttf","Barlow.ttf"] {
            CTFontManagerRegisterFontsForURL(base.appendingPathComponent(name) as CFURL,.process,nil)
        }
        let screen = NSScreen.screens.first!
        let full = args.contains("--full")
        let rect = full ? screen.frame : screen.visibleFrame
        let w = CGFloat(Double(option("--width") ?? "") ?? rect.width*(full ? 1:0.85))
        let h = CGFloat(Double(option("--height") ?? "") ?? rect.height*(full ? 1:0.85))
        let frame = CGRect(x:rect.midX-w/2,y:rect.midY-h/2,width:w,height:h)
        win = RaceWindow(contentRect:frame,styleMask:full ? [.borderless]:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false,screen:screen)
        win.title = "APEX  •  Riviera Grand Prix"
        win.backgroundColor = .black;win.acceptsMouseMovedEvents = true
        win.minSize = NSSize(width:850,height:450)
        win.delegate = self;win.collectionBehavior = [.fullScreenPrimary]
        do {game = try Game(size:frame.size)}
        catch {
            NSLog("Cannot initialize APEX: %@",String(describing:error))
            if !testing {NSAlert(error:error).runModal()}
            NSApp.terminate(nil);return
        }
        win.title="APEX  •  "+["Riviera","Mont Azure","Cap Soleil","Monza"][game.circuit]+" Grand Prix"
        win.contentView = game;win.makeFirstResponder(game)
        if backgroundTest {
            win.ignoresMouseEvents=true
            win.orderBack(nil)
            // A fully occluded window can have its display link suspended.
            let limit=(Double(option("--seconds") ?? "") ?? 4.2)+5
            DispatchQueue.main.asyncAfter(deadline:.now()+limit) { NSApp.terminate(nil) }
        } else {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps:true)
        }
        game.run()
    }
    func windowDidResignKey(_ notification:Notification){game?.resign()}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
}
let app = NSApplication.shared, delegate = Delegate()
app.setActivationPolicy(backgroundTest ? .accessory:.regular)
let menu = NSMenu(),item = NSMenuItem()
menu.addItem(item)
let submenu = NSMenu()
submenu.addItem(withTitle:"Quit APEX",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
item.submenu = submenu
app.mainMenu = menu
app.delegate = delegate
app.run()
