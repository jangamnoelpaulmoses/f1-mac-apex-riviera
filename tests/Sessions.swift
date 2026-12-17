import Foundation

private let dt = 1.0 / 120
private func expect(_ ok: Bool, _ label: String) {
    if !ok {
        FileHandle.standardError.write(Data("FAILED \(label)\n".utf8))
        exit(1)
    }
}
private func near(_ a: Double, _ b: Double, _ tolerance: Double = 1e-7) -> Bool {
    abs(a-b) <= tolerance
}

private final class SessionTest {
    let race: Race
    let replay = ReplayBuffer()
    var weather = Conditions()
    private var surface = 0
    var car: Car {race.cars[0]}
    var track: Track {race.track}

    init(_ course: Int = 0) {race = Race(track: Track(course))}

    // Mirror the game's start order. Weather must be established before
    // Race.reset chooses an automatic compound.
    func start(_ surface: Int, flying: Bool, laps: Int = 1, players: Int = 1) {
        self.surface = surface
        race.timeTrial = flying
        weather.reset(surface,race)
        race.reset(players,laps)
        if flying {
            car.d = 0; car.x = 0; car.v = min(68,race.speedLimit(0)*0.88)
            car.gear = 5; car.wheelSpeed = SIMD4(repeating:car.v/0.36)
        }
        replay.clear()
        replay.record(race,weather,0)
    }

    func tick(_ inputs: [DriverInput], _ pulse: Float = 0) {
        weather.tick(surface,race)
        race.tick(dt,inputs)
        replay.record(race,weather,pulse)
    }

    func drive() {
        let limit = race.speedLimit(car.d)
        let steer = track.bend(car.d+4)*car.v*car.v*0.014-car.x*0.17
        tick([DriverInput(gas:car.v<limit*0.93 ? 1:0, brake:car.v>limit*0.97 ? 0.7:0,
                          steer:max(-1,min(1,steer)))])
    }
}

private func qualifying(_ course: Int) {
    let s = SessionTest(course)
    var times = [String]()
    for surface in [0,1,2] {
        s.start(surface,flying:true)
        let c = s.car, others = s.race.cars.dropFirst().map { $0.d }
        let first = s.replay.position(0)!
        expect(first.cars.count==1 && first.cars[0].v>50 && first.cars[0].d==0,"rolling start")
        for _ in 0..<(150*120) {
            s.drive()
            if c.finish>0 {break}
        }
        expect(c.finish>0 && near(c.lastLap,c.bestLap) && near(c.bestLap,c.finish),"flying lap timing")
        expect(s.race.cars.dropFirst().map { $0.d }==others && c.draft==0,"isolated session")
        let grid = qualify(s.race,lap:c.bestLap)
        // Require an attainable front row. The uncorrected braking profile
        // omitted acceleration time and could put every real lap at the back.
        expect(qualify(s.race,lap:c.bestLap*0.93)<=2 && qualify(s.race,lap:c.bestLap*1.11)>=Grid.count-1,"grid pace range")
        expect((1...Grid.count).contains(grid) && qualify(s.race,lap:c.bestLap+1)>=grid,"grid order")
        times.append(String(format:"%.2fs P%d",c.bestLap,grid))
        s.race.gridPosition = grid
        s.start(surface,flying:false)
        let slots = s.race.cars.map { $0.place }.sorted()
        expect(c.place==grid && slots==Array(1...Grid.count) && c.d==(-10-Double(grid-1)*7),"assigned grid")
        expect(c.v==0 && c.finish==0 && c.bestLap==0 && s.replay.duration==0,"clean race restart")
        expect(s.replay.position(0)?.cars.count==Grid.count,"race field in replay")
    }
    print("Course \(course) flying laps in dry, damp and wet conditions",times.joined(separator:", "))
}

private func rainAndRecovery() {
    let s = SessionTest()
    // A tiny correction across a cell boundary must neither move the
    // whole tyre footprint nor change grip abruptly at a drying line.
    let road=s.track
    for x in [-11.0,-5.0,0.0,5.0,11.0] {
        road.clearWater()
        road.displace(10,x-0.001,75,dt)
        let left=road.displaced
        road.clearWater()
        road.displace(10,x+0.001,75,dt)
        expect(zip(left,road.displaced).allSatisfy{abs($0-$1)<0.00002},"continuous wet tyre footprint")
        for _ in 0..<45 {road.displace(10,x+0.50,75,dt)}
        expect(abs(road.water(10,x-0.001,0.5)-road.water(10,x+0.001,0.5))<0.001,"continuous grip across lanes")
    }
    s.start(3,flying:true)
    var peakWater = 0.0, peakRain = 0.0, peakTime = 0.0, waterAfterRain = 0.0
    var peakFilm: Float = 0
    let original = s.weather.water
    for _ in 0..<(110*120) {
        s.drive()
        expect(s.weather.rain==s.track.rain && s.weather.water==s.race.wetness,"weather propagated")
        if s.weather.water>peakWater {
            peakWater=s.weather.water; peakTime=s.race.time; peakFilm=s.weather.film
        }
        peakRain=max(peakRain,s.weather.rain)
        if s.weather.rain==0 && peakRain>0.95 {waterAfterRain=max(waterAfterRain,s.weather.water)}
        if s.car.finish>0 && s.weather.cycle>1.02 {break}
    }
    expect(peakRain>0.99 && peakWater>0.9 && waterAfterRain>0.55,"front passes, surface remains wet")
    expect(s.car.finish>0 && s.weather.water<peakWater-0.25 && s.weather.film<peakFilm,"surface dries")
    let latest = s.replay.position(s.replay.duration)!
    expect(near(s.replay.position(0)!.weather.water,original),"replay first weather")
    expect(near(s.replay.position(peakTime)!.weather.water,peakWater,0.005),"replay peak weather")
    expect(latest.weather.water<peakWater-0.24,"replay dry-down")

    s.start(2,flying:true)
    let water = { (x: Double) in s.track.water(10,x,s.weather.water) }
    let before=water(0), untouched=water(4)
    for _ in 0..<48 {s.drive()}
    let displaced=water(0)
    expect(displaced<before-0.006 && near(untouched,water(4)),"tyres clear a local strip")
    // A one-second map clone should retain the strip even as the live
    // water cells refill and another part of the circuit gets displaced.
    for _ in 0..<120 {s.drive()}
    let idx=Int(10*Double(Track.bins)/s.track.length)*Track.lanes+12
    let mark=s.replay.position(1.2)!.water
    expect(mark.count==Track.bins*Track.lanes && mark[idx]>0.008 && mark[idx+4]==0,"local water snapshot")
    for _ in 0..<(19*120) {s.drive()}
    expect(water(0)>displaced && near(water(0),before,0.01),"rain replenishes water")
    expect(s.replay.position(20)!.water[idx]==0,"replay replenishment")
    expect(s.replay.position(1.2)!.water==mark && s.replay.position(0)!.water[idx]==0,"earlier water snapshot preserved")
    s.start(0,flying:false)
    expect(s.track.drying==0 && s.track.displaced.allSatisfy {$0==0}
        && s.replay.position(0)!.water.allSatisfy {$0==0},"reset clears standing water")
    print("Passed storm progression, replay weather, local drying, rain replenishment and dry restart")
}

private func serviceTiming() {
    let s = SessionTest()
    s.start(2,flying:false,laps:2)
    s.race.requestPit(0); s.race.requestPit(0)
    expect(!s.car.pitRequested,"cancel pit request")
    s.race.requestPit(0)
    s.car.d=s.track.length-238; s.car.v=27; s.car.x=0
    s.car.damage=0.25; s.car.wingDamage=0.4; s.car.penalty=2
    var stopped = 0.0, expected = 0.0, distance = 0.0
    for _ in 0..<(55*120) {
        s.drive()
        let c=s.car
        if c.pitTime>0 && stopped==0 {
            stopped=s.race.time; expected=c.pitTime; distance=c.d
            expect(near(expected,2.32+4*0.25+2.5*0.4+2),"damage, wing and penalty service time")
        }
        if c.pitTime>0 {expect(abs(c.d-distance)<0.02,"car stationary during service")}
        if c.stops==1 {
            expect(near(s.race.time-stopped,expected,dt+1e-6),"service duration")
            expect(c.penalty==0 && c.wingDamage==0 && c.damage==0 && c.compound==3,"service result")
            break
        }
    }
    expect(s.car.stops==1 && stopped>0,"pit stop actually completed")
    let halfway=s.replay.position(stopped+expected*0.5)!.cars[0]
    expect(near(halfway.d,distance,0.02) && near(halfway.pitTime,expected*0.5,0.05),"recorded pit service")
    print(String(format:"Passed %.2fs pit service, repairs, penalty and replay",expected))
}

private func replayIntegrity() {
    let s=SessionTest()
    s.start(0,flying:true)
    let start=s.car.d
    for _ in 0..<4 {s.drive()}
    let end=s.car.d
    expect(near(s.replay.duration,4*dt),"one sampled interval")
    let mid=s.replay.position(2*dt)!
    expect(near(mid.cars[0].d,(start+end)*0.5) && near(mid.time,2*dt),"subframe interpolation")
    // The flying start shifts up immediately. Retain the starting gear until
    // its sampled change even while the car's location is interpolating.
    expect(s.replay.position(0)!.cars[0].gear==5 && mid.cars[0].gear==5,"no early gear change")
    expect(s.replay.position(4*dt)!.cars[0].gear==s.car.gear && s.car.gear>5,"captured upshift")
    for _ in 0..<700 {s.drive()}
    let live=s.car.d, liveTime=s.race.time
    let at=s.replay.position(1.1)!
    let last=s.replay.position(9999)!
    let first=s.replay.position(-90)!
    let again=s.replay.position(1.1)!
    expect(near(first.time,0) && near(last.time,s.replay.duration),"seek clamping")
    expect(again.cars[0].d==at.cars[0].d && again.cars[0].yaw==at.cars[0].yaw,"repeatable reverse seek")
    expect(s.car.d==live && s.race.time==liveTime,"replay does not mutate live state")
    s.replay.clear()
    expect(s.replay.duration==0 && s.replay.position(0)==nil,"empty replay")
    s.start(0,flying:false,players:2)
    let a=s.car,b=s.race.cars[1]
    a.d=81; a.x=0; a.v=65; b.d=86.52; b.x=0.9; b.v=25
    for _ in 0..<4 {s.tick([DriverInput(),DriverInput()],0.66)}
    let incident=s.replay.position(s.replay.duration)!
    expect(incident.flags==2 && incident.cars[0].impact>0 && incident.reaction>0.6,"recorded caution and reaction")
    expect(s.replay.position(2*dt)!.cars[0].damage==0 && incident.cars[0].damage>0,"no damage before contact sample")
    s.start(1,flying:false)
    let next=s.replay.position(0)!
    expect(next.flags==0 && next.cars[0].impact==0 && next.reaction==0,"restart clears incident")
    a.tyres[1].punctured=true
    a.tyres[2].brakeTemperature=860
    for _ in 0..<4 {s.tick([DriverInput()])}
    let wheel=s.replay.position(4*dt)!.cars[0]
    expect(wheel.puncture && wheel.flatMask==2,"only the damaged rear wheel loses pressure")
    expect(wheel.brakeHeat[2]>0.6 && wheel.brakeHeat[0]==0,"individual brake temperatures")
    expect(s.replay.position(0)!.cars[0].flatMask==0,"earlier frames retain undamaged tyres")
    print("Passed replay interpolation, seek boundaries, repeated seeks, incident, wheel state and restart")
}

private func circularRecording() {
    let s=SessionTest()
    s.start(0,flying:true)
    // Force the twelve-minute buffer to wrap, then seek on both sides of
    // its physical boundary. Keep a single car so the memory cost stays low.
    for _ in 0..<(721*120) {s.tick([DriverInput()])}
    let first=s.replay.position(0)!, last=s.replay.position(s.replay.duration)!
    expect(near(s.replay.duration,720-1.0/30) && near(last.time,s.race.time),"recording duration cap")
    expect(near(last.time-first.time,s.replay.duration),"wrapped recording origin")
    for clock in [0.03,718.93,718.97,719.0,719.35] {
        expect(near(s.replay.position(clock)!.time,first.time+clock),"monotonic wrap interpolation")
    }
    print("Passed twelve-minute replay rollover")
}

private func pairedDrivers() {
    // Feed identical, quantized control pairs into two isolated simulations
    // as the connected game does. Neither replay seeking nor sampling the
    // opposite camera can be allowed to perturb the second driver's state.
    let a=SessionTest(1), b=SessionTest(1)
    a.start(3,flying:false,laps:2,players:2)
    b.start(3,flying:false,laps:2,players:2)
    for frame in 0..<(60*55) {
        let steer=Double((frame/96)%3-1)*0.375
        let controls=[DriverInput(gas:1,steer:steer,boost:frame%90<30),
                      DriverInput(gas:0.875,brake:frame%235<18 ? 0.5:0,steer:-steer)]
        for _ in 0..<2 {a.tick(controls); b.tick(controls)}
        if frame%60==0 {
            _=a.replay.position(a.replay.duration*0.5)
            _=b.car.sample(0.95)
            expect(a.track.displaced==b.track.displaced && a.weather.water==b.weather.water,"paired weather")
            for (x,y) in zip(a.race.cars,b.race.cars) {
                expect(x.d==y.d && x.x==y.x && x.v==y.v && x.spin==y.spin &&
                    x.damage==y.damage && x.wheelSpeed==y.wheelSpeed,"paired car \(x.i)")
            }
        }
    }
    print("Passed paired simulation determinism across 3,300 two-driver input frames")
}

for circuit in 0...3 {qualifying(circuit)}
rainAndRecovery()
serviceTiming()
replayIntegrity()
circularRecording()
pairedDrivers()
