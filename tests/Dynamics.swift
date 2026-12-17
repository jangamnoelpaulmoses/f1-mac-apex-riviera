import Foundation

func check(_ passed: Bool, _ name: String) {
    if !passed {
        FileHandle.standardError.write(Data("FAILED \(name)\n".utf8))
        exit(1)
    }
}

let dt=1.0/120
let track=Track(), race=Race(track: track)
let a=race.cars[0], b=race.cars[1]
check(Grid.count==22 && race.cars.count==22,"2026 field of 22 cars")
for grid in 1...Grid.count {
    race.selection=grid-1
    race.gridPosition=grid
    race.reset(1)
    check(a.place==grid && Set(race.cars.map { $0.place }).count==Grid.count,"qualifying grid")
    check(Set(race.cars.map { $0.d }).count==Grid.count,"distinct starting slots")
}
race.gridPosition=9; race.selection=0
race.timeTrial=true
race.reset(1)
a.d=10; a.v=23; a.x=7.08
b.d=a.d; b.v=22; b.x=a.x
race.tick(dt,[DriverInput(gas:1)])
check(a.wheelLift[2]>a.wheelLift[0]+0.036,"left tyre climbs the kerb")
check(a.impact==0 && a.draft==0 && b.d==10,"isolated time trial")
let r=a.sample(0.5)
check(abs(r.wheelLift[2]-a.wheelLift[2]*0.5)<0.00001,"wheel interpolation")
for _ in 0..<25 {race.tick(dt,[DriverInput(gas:1,steer:0.2)])}
check(a.heave>0 && a.roll>0 && a.tyres[0].load != a.tyres[2].load,"sprung mass and weight transfer")
check(a.tyres[1].temperature != a.tyres[0].temperature && a.wear>0,"individual tyre evolution")
print("Passed qualifying grid, isolated lap, kerb response, tyre temperature and suspension")

func stop(_ wet: Double,_ compound: Int) -> Double {
    race.wetness=wet; race.compound=compound
    race.reset(1)
    a.d=0; a.x=0; a.v=65; a.boost=0
    for _ in 0..<1200 {
        race.tick(dt,[DriverInput(brake:1)])
        if a.v<0.05 {break}
    }
    check(a.v<0.05 && a.boost>0 && a.tyres[0].brakeTemperature>220,"braking and regeneration")
    if wet>0 {check(track.displaced.contains { $0>0 },"water displaced by tyres")}
    return a.d
}
let dry=stop(0,1), wet=stop(0.95,1), rain=stop(0.95,3)
check(wet>dry*1.1 && wet>rain && rain>dry,"compound-dependent wet braking")
print("Passed 234 km/h stops (metres), dry soft \(Int(dry)), wet soft \(Int(wet)), wet rain \(Int(rain))")
race.timeTrial=false; race.compound=0; race.wetness=0
race.reset(2)
a.d=81; a.x=0; a.v=65
b.d=86.52; b.x=0.90; b.v=25
race.tick(dt,[DriverInput(),DriverInput()])
check(a.damage>0 && a.wingDamage>0 && a.penalty>0,"offset contact and incident penalty")
check(race.safetyCar>0 && race.yellow>0,"local flag and virtual safety car")
for _ in 0..<465 {
    let old=a.spin, d=a.d
    race.tick(dt,[DriverInput(),DriverInput()])
    check(abs(a.spin-old)<0.035 && a.d>=d,"continuous rotation and lap progress")
}
check(abs(abs(a.spin)-2*Double.pi)<0.001,"spin completion")
race.reset(1)
check(a.spin==0 && a.pitch==0 && a.wingDamage==0 && a.penalty==0 && race.safetyCar==0,"restart state")
print("Passed offset impact, damage, spin recovery, flags, penalties and reset")

for variant in 0...3 {
    let track=Track(variant), race=Race(track: track)
    for wetness in [0.0,0.92] {
        race.wetness=wetness
        race.reset(1,2)
        race.requestPit(0)
        let driver=race.cars[0]
        driver.d=track.length-231; driver.x=0
        driver.v=0.68*race.speedLimit(driver.d)
        driver.wingDamage=0.25; driver.strike[2]=0.27
        driver.penalty=1
        let fuel=driver.fuel
        var seen=false
        for _ in 0..<4800 {
            race.tick(dt,[DriverInput(gas:0.45)])
            if driver.pitTime>0 {
                check(abs(driver.x-(variant==3 ? -9.55:9.55))<0.32 && driver.v<0.8,"stationary service on course \(variant)")
                seen=true
            }
            if driver.stops>0 && !driver.inPit {break}
        }
        check(seen && driver.stops==1 && !driver.inPit,"pit entry and exit on course \(variant)")
        check(driver.fuel<fuel && driver.penalty==0 && driver.wingDamage==0 && driver.strike == .zero,"completed service")
        check(driver.compound==(wetness>0.5 ? 3:1),"automatic compound")
    }
    // A mid-race downpour sends an entire field through the same service
    // lane. The queue must resolve and every driver must rejoin the race.
    race.wetness=0
    race.reset(0,2)
    for i in 0..<(300*120) {
        if i==2400 { race.wetness=0.85 }
        race.tick(dt,[])
        if race.cars.allSatisfy({$0.finish>0}) {break}
    }
    check(race.cars.allSatisfy({$0.stops>0 && $0.finish>0 && $0.compound==3}),"field pit strategy \(variant)")
    print("Passed course \(variant) dry and rain stops, repairs, penalty service and 22-car tyre change")
}

// Real passage times at trackside timing loops, including the start/finish
// detector. Both drivers cross in the same tick, in reverse array order.
func timingAndOvertake() {
    let t=Track(3), race=Race(track:t)
    let a=race.cars[0], b=race.cars[1]
    race.reset(2,3)
    check(race.gapSeconds(a,b)==nil,"new race clears all timing markers")
    a.v=60; b.v=60
    a.d = -0.3; b.d = -0.1
    let neutral = [DriverInput(),DriverInput()]
    race.tick(dt,neutral)
    check(abs((race.gapSeconds(b,a) ?? -1)-0.2/60)<0.0001,"interpolated sub-tick gap")
    check(!a.overtake && !b.overtake,"no entitlement from the starting grid")
    a.d=t.length-0.3; b.d=t.length-0.1
    race.tick(dt,neutral)
    check(a.overtake && !b.overtake && a.lap==2 && b.lap==2,"timing order determines Overtake eligibility")
    for _ in 0..<130 {race.tick(dt,neutral)}
    a.d=t.length*2-0.1
    race.tick(dt,neutral)
    check(!a.overtake && a.lap==3,"entitlement expires after one lap")
    race.reset(2)
    check(race.gapSeconds(a,b)==nil && !a.overtake && !b.overtake,"timing and entitlement reset")
}

func activeAero() {
    let race=Race(track:Track(3)), c=race.cars[0]
    race.timeTrial=true
    race.reset(1)
    c.d=150; c.v=60
    for _ in 0..<30 {
        let old=c.activeAero
        race.tick(dt,[DriverInput(gas:1,boost:true)])
        check(c.activeAero>=old && c.activeAero-old<0.05,"finite flap opening rate")
        check(abs(c.sample(0.5).activeAero-0.5*(old+c.activeAero))<1e-9,"interpolated flap angle")
    }
    let remaining=c.boost
    check(c.activeAero==1 && c.boosting && remaining<1 && remaining>=1-0.25*150000/4000000-1e-9,"straight mode and boost cap")
    for _ in 0..<16 {race.tick(dt,[DriverInput(brake:1)])}
    check(c.activeAero==0 && c.boost>remaining,"braking closes flaps and harvests energy")
    for _ in 0..<45 {race.tick(dt,[DriverInput(gas:1)])}
    check(c.activeAero==1,"straight mode returns when off brakes")
    race.wetness=0.92
    for _ in 0..<16 {race.tick(dt,[DriverInput(gas:1)])}
    check(c.activeAero==0,"rain inhibits low-drag aero")
    race.reset(1)
    check(c.activeAero==0 && c.boost==1,"aero and ERS reset")
}

timingAndOvertake()
activeAero()
print("Passed interpolated timing loops, Overtake eligibility, Boost cap and active aero")
