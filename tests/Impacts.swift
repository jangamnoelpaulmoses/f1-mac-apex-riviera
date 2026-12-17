import Foundation

private let dt=1.0/120
private let controls=[DriverInput(),DriverInput()]

private func expect(_ passed: Bool, _ name: String) {
    if !passed {
        FileHandle.standardError.write(Data("FAILED \(name)\n".utf8))
        exit(1)
    }
}

private func rearEnd(_ offset: Double, steering: Double=0) -> Double {
    let race=Race(track:Track())
    var conditions=Conditions()
    conditions.reset(0,race)
    race.reset(2)
    let a=race.cars[0], b=race.cars[1], tape=ReplayBuffer()
    a.d=81; a.x=0; a.v=65
    b.d=86.52; b.x=offset; b.v=25
    let initialMomentum=a.v+b.v
    let initialEnergy=a.v*a.v+b.v*b.v
    tape.record(race,conditions,0)
    race.tick(dt,controls)
    guard let first=a.hit, let second=b.hit else { fatalError("Missing contact") }
    expect(first.kind==0 && second.kind==0,"car event type")
    expect(first.point.y>2.6 && second.point.y < -2.4,"wing contact points")
    expect(a.strike.x+a.strike.z>0 && a.strike.y+a.strike.w==0,"front impact leaves rear intact")
    expect(b.strike.x+b.strike.z==0 && b.strike.y+b.strike.w>0,"rear impact leaves nose intact")
    if offset != 0 {expect((a.strike.z>a.strike.x)==(offset>0),"impact deforms the struck corner")}
    expect(first.normal.y>0.98 && second.normal.y < -0.98,"opposite event normals")
    expect(first.velocity.y>64 && second.velocity.y>24,"pre-contact speeds")
    expect(first.energy>70 && second.energy>70,"impact energy reported on both bodies")
    expect(a.v*a.v+b.v*b.v<initialEnergy && abs(a.v+b.v-initialMomentum)<0.3,"momentum transfer and energy loss")
    expect(abs(first.point.x-offset*0.7)<0.12,"off-centre contact patch")
    tape.record(race,conditions,1)
    var peak=0.0
    for _ in 0..<490 {
        let before=a.spin, progress=a.d
        race.tick(dt,[DriverInput(steer:steering),DriverInput()])
        tape.record(race,conditions,0)
        expect(abs(a.spin-before)<0.035 && a.d>=progress,"continuous spin and progress")
        peak=max(peak,abs(a.spin))
    }
    expect(tape.position(0)!.cars[0].hit==nil,"impact before collision")
    expect(tape.position(0.05)!.cars[0].hit?.time==first.time,"event retained between replay frames")
    expect(tape.position(0.05)!.cars[0].hit?.point==first.point,"stable contact origin during replay seek")
    let finalAngle=a.spin
    if offset==0 {expect(peak<0.05,"centred contact has no spurious spin")}
    race.reset(2)
    expect(a.strike == .zero && b.strike == .zero,"restart restores bodywork")
    expect(a.hit==nil && b.hit==nil && a.sample(0.5).hit==nil && a.steerAngle==0,"restart removes contact history")
    return finalAngle
}

private func verifyHulls() {
    // Both approach paths have the same lateral gap. Only the turned car's
    // front wing reaches across the gap before the end of the first tick.
    for heading in [0.0,0.25] {
        let race=Race(track:Track())
        race.reset(2)
        let a=race.cars[0], b=race.cars[1]
        a.x=0; a.d=95; a.v=53; a.yaw=heading
        b.x=2.49; b.d=95; b.v=53; b.vx = -6
        race.tick(dt,controls)
        if heading==0 {expect(a.hit==nil && b.hit==nil,"clear side gap")}
        else {expect((a.hit?.point.y ?? 0)>2.5,"oriented front wing")}
    }
}

private func barrier(_ side: Double,_ lateral: Double) -> CrashEvent {
    let race=Race(track:Track())
    race.timeTrial=true
    race.reset(1)
    let car=race.cars[0]
    car.x=10.65*side; car.d=95; car.v=56; car.vx=lateral*side
    var event: CrashEvent?
    for _ in 0..<210 {
        let d=car.d, yaw=car.yaw, x=car.x
        race.tick(dt,[DriverInput(gas:0.75)])
        expect(car.d>=d && abs(car.x-x)<0.18 && abs(car.yaw-yaw)<0.025,"barrier continuity")
        expect(abs(car.x)<=10.7701,"barrier clearance")
        if let hit=car.hit {
            if event==nil {event=hit}
            expect(hit.time==event!.time,"no repeated impulse from a glancing scrape")
        }
    }
    guard let hit=event else {fatalError("No barrier impulse")}
    expect(hit.kind==1 && hit.normal.x*side>0.98 && hit.point.x*side>0.88,"barrier normal and local side")
    expect(abs(car.x)<8 && car.v>30,"assisted recovery retains forward speed")
    return hit
}

private func kerbAndRack() {
    let race=Race(track:Track())
    race.timeTrial=true
    race.reset(1)
    let car=race.cars[0]
    car.x=0; car.d=40; car.v=37
    var peak=0.0, difference=0.0
    for _ in 0..<67 {
        let previous=car.steerAngle
        let before=car.sample(1).scrub
        race.tick(dt,[DriverInput(gas:0.4,steer:0.72)])
        peak=max(peak,car.steerAngle)
        difference=max(difference,abs(car.tyres[0].slipAngle-car.tyres[2].slipAngle))
        expect(abs(car.steerAngle-previous)<=4.21*dt,"rack speed limit")
        expect(abs(car.sample(0.5).steerAngle-(previous+car.steerAngle)*0.5)<1e-8,"rack interpolation")
        let after=car.sample(1).scrub, middle=car.sample(0.5).scrub
        for i in 0..<4 {
            let tyre=car.tyres[i]
            let slip=max(abs(tyre.slip),1.24*abs(tyre.slipAngle))
            expect(after[i]==Float(min(1,slip)),"individual skid mark strength")
            expect(abs(middle[i]-0.5*(before[i]+after[i]))<1e-6,"continuous skid mark strength")
        }
    }
    expect(peak>0.04 && difference>0.001 && car.x>0.6,"independent inside and outside slip")
}

private func monza() {
    let track=Track(3), race=Race(track:track)
    // The wall closes across the approach to the first chicane. A car
    // travelling straight ahead should strike it with its leading wing.
    let approach=Race(track:track)
    approach.timeTrial=true
    approach.reset(1)
    let car=approach.cars[0]
    car.d=614; car.x=track.barrier(car.d,1)-2.08; car.v=27
    for _ in 0..<8 where car.hit==nil {approach.tick(dt,[DriverInput()])}
    guard let hit=car.hit else {fatalError("Missing angled barrier contact")}
    expect(hit.kind==1 && hit.normal.y>0.15 && hit.point.y>2.6,"angled barrier catches leading wing")
    expect(car.v<27 && car.vx<0,"redirected velocity along narrowing barrier")
    for water in [0.0,0.92] {
        race.wetness=water
        race.reset(1,1)
        race.requestPit(0)
        let c=race.cars[0]
        var serviced=false
        for _ in 0..<(210*120) {
            let limit=race.speedLimit(c.d)
            let steer=track.bend(c.d+4)*c.v*c.v*0.014-c.x*0.17
            race.tick(dt,[DriverInput(gas:c.v<limit*0.93 ? 1:0,brake:c.v>limit*0.97 ? 0.7:0,
                steer:max(-1,min(1,steer)))])
            if c.pitTime>0 {
                serviced=true
                expect(abs(c.x+9.55)<0.35,"Monza right side service")
            }
            if race.cars.allSatisfy({$0.finish>0}) {break}
        }
        expect(serviced && c.stops==1 && race.cars.allSatisfy({$0.finish>0}),"22-car Monza classification")
        print("Monza with one service stop, water \(water), \(Int(race.time)) seconds to last finisher")
    }
}

let centred=rearEnd(0), left=rearEnd(0.90), right=rearEnd(-0.90)
expect(centred==0 && left>6.2 && right < -6.2,"opposite spins from opposite offsets")
let caught=rearEnd(0.90,steering:-1)
expect(abs(caught)<0.05,"countersteer changes spin outcome")
print("Passed impact energy, yaw direction, countersteering, event replay and restart")
verifyHulls()
for side in [-1.0,1.0] {
    let light=barrier(side,3), heavy=barrier(side,11)
    expect(heavy.energy>2*light.energy,"increasing impact severity")
}
kerbAndRack()
print("Passed oriented hulls, both barriers, rack movement and individual tyre slip")
monza()
