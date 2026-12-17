// App-level regression. The runner compiles this in the same source file as
// Game with a muted --bench host, without opening a second application window.
extension Game {
    func exercise() {
        precondition(testing && muted && players==0)
        func runToFinish() {
            countdown=0
            var n=0
            while mode=="race" && n<6500 {
                simulate(1.0/30)
                n+=1
            }
            precondition(mode=="finish" && race.cars[0].finish>0)
        }
        precondition(Grid.count==22 && Set(Grid.entries.map{$0.number}).count==22)
        for i in 0..<Grid.count {
            precondition(Set((0..<Grid.count).map{Grid.index($0,i)}).count==22)
            precondition(Grid.index(0,i)==i)
        }
        command("prev");precondition(selection==21)
        command("drivers");precondition(overlay.highlightedDriver==21)
        command("photo");precondition(photography.superview != nil)
        command("left");command("back");precondition(photography.superview==nil)
        command("pick");precondition(mode=="home" && selection==21)
        command("next");precondition(selection==0)
        for _ in 0..<3 {command("response")}
        precondition(input.response==0)
        for hz in [60,120,240] {
            input.clear();input.key(0,true)
            for _ in 0..<(hz/10) {_ = input.read(players:1,elapsed:1.0/Double(hz),speeds:SIMD2(75,0))}
            let tapped=input.read(players:1,elapsed:0,speeds:SIMD2(75,0))[0].steer
            precondition(abs(tapped-0.265)<0.0001)
            for _ in 0..<hz {_ = input.read(players:1,elapsed:1.0/Double(hz),speeds:SIMD2(75,0))}
            precondition(input.read(players:1)[0].steer==1)
            input.key(0,false)
            for _ in 0..<(hz/10) {_ = input.read(players:1,elapsed:1.0/Double(hz))}
            precondition(input.read(players:1)[0].steer==0)
        }
        // Alternate keys without a neutral frame, including a hitch while
        // crossing centre. Each sequence covers 100 ms in total.
        for hz in [30,60,90,120,240] {
            for direction in [-1.0,1.0] {
                let start=direction*0.265
                var value=start
                for _ in 0..<(hz/10) {
                    value=GameInput.ramp(value,-direction,0,75,1.0/Double(hz))
                }
                let expected = -direction*(0.100-0.265/13.4)*2.65
                precondition(abs(value-expected)<1e-6)
                let hitch=GameInput.ramp(start,-direction,0,75,0.08)
                precondition(abs(GameInput.ramp(hitch,-direction,0,75,0.02)-expected)<1e-6)
            }
        }
        print("Passed 30–240 Hz steering reversals and centre crossings in an 80 ms frame")
        for n in -100...100 {
            let x=Double(n)/100
            let a=GameInput.curve(x,0,70), b=GameInput.curve(x,1,70), c=GameInput.curve(x,2,70)
            precondition(abs(a)<=abs(b) && abs(b)<=abs(c) && c==x)
            precondition(a == -GameInput.curve(-x,0,70))
        }
        print("Passed 22 driver slots, photo gallery, symmetric steering curves and 60/120/240 Hz taps")
        // Exercise the complete path from key to lateral motion. A smooth
        // input ramp alone used to pass even as the car yawed back on release.
        let straight=Race(track:Track(3)), car=straight.cars[0], dt=1.0/120
        straight.timeTrial=true
        for wet in [0.0,0.92] {
            straight.wetness=wet
            for direction in [-1.0,1.0] {
                for speed in [55.0,75.0,90.0] {
                    for ticks in [12,36,54] {
                        straight.reset(1)
                        car.d=140; car.x=0; car.v=speed; car.gear=7
                        input.clear()
                        let key:UInt16 = direction>0 ? 0:2
                        var peak=0.0, reverse=0.0, minRack=0.0
                        for i in -40..<230 {
                            if i==0 || i==ticks {input.key(key,i==0)}
                            var controls=input.read(players:1,elapsed:dt,speeds:SIMD2(car.v,0))[0]
                            controls.gas=0.76
                            straight.tick(dt,[controls])
                            peak=max(peak,car.x*direction)
                            reverse=max(reverse,peak-car.x*direction)
                            minRack=min(minRack,car.steerAngle*direction)
                            precondition(car.hit==nil && car.yaw*direction > -0.004)
                        }
                        precondition(peak>0.10 && reverse<0.025 && abs(car.vx)<0.12)
                        if speed==75 && ticks==36 {
                            precondition(peak>1.4 && peak<2.0 && minRack > -0.03)
                        }
                    }
                }
                straight.reset(1)
                car.d=140; car.v=75; car.x=direction*7
                for _ in 0..<48 {straight.tick(dt,[DriverInput(gas:0.76,steer:direction*0.11)])}
                precondition(car.x*direction>7.08 && car.vx*direction>0.4 && car.hit==nil)
                for _ in 0..<60 {straight.tick(dt,[DriverInput(gas:0.76,steer:direction*(-0.55))])}
                precondition(car.vx*direction < -1)
            }
        }
        input.clear()
        print("Passed 36 high-speed key releases, light kerb inputs and deliberate countersteering in dry and rain")
        laps=1
        command("setupPage");command("circuit");command("daylight")
        command("setup");command("compound");command("surface");command("back")
        precondition(mode=="home" && track.circuit==1 && renderer.daylight==1 && setup==1 && compound==1)
        command("weekend")
        precondition(race.timeTrial && race.cars[0].v>45)
        command("hud")
        precondition(cleanView && panels[0].isHidden && stats.isHidden)
        command("pause")
        precondition(!overlay.isHidden)
        command("pause");command("hud")
        precondition(active && !panels[0].isHidden)
        runToFinish()
        let lap=race.cars[0].bestLap
        command("replay")
        precondition(mode=="replay" && camera==4 && renderer.replay?.count==1)
        command("hud")
        precondition(cleanView && overlay.isHidden)
        command("hud")
        precondition(!cleanView && !overlay.isHidden)
        command("replayForward");command("replayForward");command("replayBack")
        precondition(replayClock==5 && replayProgress>0 && race.cars[0].bestLap==lap)
        command("camera");command("space");playReplay(1)
        precondition(replayClock==5 && camera==0)
        command("back");command("advance")
        precondition(mode=="race" && race.cars[0].place==gridSlot && !qualifying && !race.timeTrial)
        runToFinish()
        command("home")
        precondition(circuit==1)
        print("Passed race setup, qualifying, replay navigation and race")
        command("championship")
        for i in 0..<4 {
            precondition(circuit==i && roundIndex==i)
            runToFinish()
            let total=points.reduce(0,+)
            precondition(total==101*(i+1))
            command("restart")
            precondition(restartTime==nil)
            command("advance")
        }
        command("home")
        precondition(circuit==1)
        print("Passed all four rounds with standings and setup restoration")
        command("split");command("pit2")
        precondition(race.cars[1].pitRequested)
        command("pause");command("restart");restart(CACurrentMediaTime()+1)
        precondition(active && !race.cars[1].pitRequested && players==2)
        command("home")
        print("Passed two-player pit input and reset")
    }
}
let host = NSApplication.shared
host.setActivationPolicy(.accessory)
let game = try Game(size: CGSize(width:1600,height:900))
game.exercise()
