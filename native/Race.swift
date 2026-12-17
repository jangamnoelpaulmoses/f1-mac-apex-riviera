import Darwin

struct DriverInput {
    var gas: Double = 0
    var brake: Double = 0
    var steer: Double = 0
    var boost = false
}

/// Retain impact origins in the snapshots used by both live views and replay.
/// All 2D vectors use (left, forward). Only the local point rotates with the
/// body. Velocity (m/s) and the outward normal use the road basis at d.
struct CrashEvent {
    let time, d, x, heading, energy: Double   // race clock, metres, radians, kJ
    let point, normal, velocity: SIMD2<Double>
    let kind: Int                            // 0 other car, 1 barrier
}

// Wheel order follows the renderer: right-front, right-rear, left-front,
// left-rear. Forces are in newtons, temperatures in Celsius, pressure in psi.
struct Tyre {
    var temperature = 78.0, pressure = 22.5, wear = 0.0, brakeTemperature = 220.0
    var load = 0.0, compression = 0.0, slip = 0.0, slipAngle = 0.0
    var punctured = false
    fileprivate var water = 0.0, suspensionDamage = 0.0
    fileprivate var patchAngle = 0.0
}

// Interpolate the two most recent completed simulation states. The car, its
// mirrors and both cameras then sample the same instant even between ticks.
struct RenderCar {
    let i: Int, gear: Int
    var d, x, v, yaw, turn, rpm, impact, curb, boostBlend, pitch, cameraSpeed: Double
    var heave, roll, spin, damage, wingDamage, wet: Double
    var steerAngle, energy, activeAero: Double
    var hit: CrashEvent?
    var wheelLift, wheelSpeed: SIMD4<Double>
    let braking, puncture: Bool
    let flatMask: Int
    var brakeHeat: SIMD4<Float>
    var scrub = SIMD4<Float>.zero
    var strike: SIMD4<Float>
    let compound: Int
    var pitTime, wear: Double

    init(_ car: Car) {
        i=car.i; gear=car.gear; d=car.d; x=car.x; v=car.v
        yaw=car.yaw; cameraSpeed=car.cameraSpeed; turn=car.turn; rpm=car.rpm
        impact=car.impact; curb=car.curb; boostBlend=car.boostBlend
        pitch=car.pitch; braking=car.braking; roll=car.roll; heave=car.heave
        wheelLift=car.wheelLift; wheelSpeed=car.wheelSpeed; spin=car.spin
        hit=car.hit; steerAngle=car.steerAngle; energy=car.boost; activeAero=car.activeAero
        pitTime=car.pitTime; wear=car.wear; puncture=car.puncture; compound=car.compound
        var flats=0
        brakeHeat = .zero
        for i in 0..<4 {
            if car.tyres[i].punctured {flats |= 1<<i}
            brakeHeat[i] = Float(max(0,min(1,(car.tyres[i].brakeTemperature-550)/415)))
            let tyre = car.tyres[i]
            scrub[i] = Float(min(1,max(abs(tyre.slip),1.24*abs(tyre.slipAngle))))
        }
        flatMask=flats; strike=car.strike
        damage=car.damage; wingDamage=car.wingDamage; wet=car.wet
    }

    func interpolating(from a: RenderCar, fraction f: Double) -> RenderCar {
        var c=self
        func lerp(_ x: Double,_ y: Double) -> Double { x+(y-x)*f }
        c.d=lerp(a.d,d); c.x=lerp(a.x,x); c.v=lerp(a.v,v)
        c.yaw=lerp(a.yaw,yaw); c.turn=lerp(a.turn,turn)
        c.rpm=lerp(a.rpm,rpm); c.impact=lerp(a.impact,impact)
        c.curb=lerp(a.curb,curb); c.boostBlend=lerp(a.boostBlend,boostBlend)
        c.cameraSpeed=lerp(a.cameraSpeed,cameraSpeed)
        c.pitch=lerp(a.pitch,pitch); c.heave=lerp(a.heave,heave)
        c.roll=lerp(a.roll,roll); c.spin=lerp(a.spin,spin)
        c.steerAngle=lerp(a.steerAngle,steerAngle); c.energy=lerp(a.energy,energy)
        c.brakeHeat=a.brakeHeat+(brakeHeat-a.brakeHeat)*Float(f)
        c.scrub=a.scrub+(scrub-a.scrub)*Float(f)
        c.activeAero=lerp(a.activeAero,activeAero)
        c.wet=lerp(a.wet,wet); c.wear=lerp(a.wear,wear)
        c.wheelLift = a.wheelLift + (wheelLift-a.wheelLift)*f
        c.wheelSpeed = a.wheelSpeed + (wheelSpeed-a.wheelSpeed)*f
        return c
    }
}

// Distances are metres. Positive lateral positions and steering angles go left.
final class Car {
    let i: Int
    var d = 0.0, x = 0.0, v = 0.0, vx = 0.0, yaw = 0.0, turn = 0.0
    var rpm = 0.22, throttle = 0.0, brake = 0.0, shift = 0.0
    var boost = 1.0, draft = 0.0, impact = 0.0, slip = 0.0, curb = 0.0
    var gear = 1, place = 0, pos = 0, lap = 1
    var braking = false, boosting = false
    var finish = 0.0, lapTime = 0.0, lastLap = 0.0, bestLap = 0.0, lapStart = 0.0

    var tyres = [Tyre](repeating:Tyre(),count:4)
    var wheelLift = SIMD4<Double>.zero, wheelSpeed = SIMD4<Double>.zero
    var roll = 0.0, heave = 0.0, pitch = 0.0, spin = 0.0
    var hit: CrashEvent?
    var steerAngle = 0.0, activeAero = 0.0, overtake = false
    fileprivate var splits = [Double]()
    fileprivate var harvested = 0.0
    var tractionLoss = 0.0, lockup = 0.0, wet = 0.0, fuel = 0.0
    // Permanent body deformation at the right front, right rear, left front and left rear.
    var strike = SIMD4<Float>.zero
    var damage = 0.0, wingDamage = 0.0, engineDamage = 0.0, penalty = 0.0
    var pitRequested = false, inPit = false, pitTime = 0.0, stops = 0, compound = 1
    var puncture: Bool { tyres.contains { $0.punctured } }
    var wear: Double { (tyres[0].wear+tyres[1].wear+tyres[2].wear+tyres[3].wear)*0.25 }
    var temperature: Double {
        (tyres[0].temperature+tyres[1].temperature+tyres[2].temperature+tyres[3].temperature)*0.25
    }
    fileprivate var pitchRate = 0.0, heaveRate = 0.0, rollRate = 0.0, yawRate = 0.0
    fileprivate var longitudinal = 0.0, lateral = 0.0, wheelVelocity = SIMD4<Double>.zero
    fileprivate var skidding = false, spinVelocity = 0.0, slideTime = 0.0, nextCollision = 0.0
    fileprivate var stopAt = 0.0, pitExit = 0.0, pitDone = false
    fileprivate var infringement = 0.0
    fileprivate var boostBlend = 0.0, cameraSpeed = 0.0, releaseTime = 0.0
    fileprivate var lastFrame: RenderCar?
    func sample(_ fraction: Double) -> RenderCar {
        let frame=RenderCar(self)
        guard let old=lastFrame, fraction<1 else {return frame}
        return frame.interpolating(from:old,fraction:max(0,fraction))
    }
    fileprivate var understeer = 0.0, previousD = 0.0
    fileprivate var pass = 0.0, passTime = 0.0, obstacle = 0
    fileprivate let reaction, aggression: Double
    fileprivate var pace=0.96

    init(_ index: Int) {
        i = index
        reaction = 0.16 + Double((i * 7) % 9) * 0.025
        aggression = 0.24 + Double((i*3+2)%10)*0.078
        reset()
    }

    fileprivate func reset(grid: Int? = nil) {
        place = grid ?? i+1
        pace = 0.96 - 0.003 * Double(place-1) + sin(Double(i) * 7.83) * 0.012
        d = -10 - Double(place - 1) * 7
        x = place % 2 == 1 ? 2.6 : -2.6
        previousD = d; lastFrame = nil; boostBlend = 0; pitch = 0
        cameraSpeed = 0; releaseTime = 0
        activeAero=0; overtake=false; harvested=0; splits.removeAll(keepingCapacity:true)
        v = 0; vx = 0; yaw = 0; turn = 0
        rpm = 0.22; throttle = 0; brake = 0; shift = 0
        boost = 1; draft = 0; impact = 0; slip = 0; curb = 0
        gear = 1; pos = 0; lap = 1
        braking = false; boosting = false
        finish = 0; lapTime = 0; lastLap = 0; bestLap = 0
        understeer = 0; lapStart = 0
        pass = 0; passTime = 0; obstacle = 0
        wheelLift = .zero; wheelSpeed = .zero; wheelVelocity = .zero
        roll = 0; heave = 0; spin = 0; skidding = false; spinVelocity = 0; slideTime = 0
        pitchRate = 0; rollRate = 0; heaveRate = 0; yawRate = 0
        tractionLoss = 0; lockup = 0; wet = 0; longitudinal = 0; lateral = 0
        damage = 0; wingDamage = 0; engineDamage = 0; penalty = 0; nextCollision = 0
        hit=nil; steerAngle=0; strike = .zero
        pitRequested = false; inPit = false; pitTime = 0; stops = 0
        pitDone = false; stopAt = 0; pitExit = 0
        infringement = 0
    }
}

// Convex pieces grouped along an open-wheel chassis. Combining pieces lets a
// tyre run beside a narrow sidepod without hitting an invisible rectangular
// car. A wheel or wing can make contact before the centre of the other car.
private typealias V = SIMD2<Double>
@inline(__always) private func dot2(_ a: V, _ b: V) -> Double { a.x*b.x+a.y*b.y }
@inline(__always) private func tangent(_ v: V) -> V {V(v.y,-v.x)}
@inline(__always) private func rotate2(_ v: V, _ angle: Double) -> V {
    let c=cos(angle), s=sin(angle)
    return V(c*v.x+s*v.y,c*v.y-s*v.x)
}
private struct Section {
    let z, halfWidth, halfLength: Double
    init(_ z: Double,_ w: Double,_ length: Double) {
        self.z=z; halfWidth=w; halfLength=length
    }
}
private let chassis = [Section(2.61,0.90,0.25), Section(1.74,0.95,0.36),
                       Section(1.04,0.39,1.47), Section(-0.39,0.795,1.5),
                       Section(-1.66,0.945,0.36), Section(-2.26,0.588,0.286)]

private struct Hull {
    let centre, across, along: V
    init(_ point:V, _ angle:Double) {
        centre=point
        along=V(sin(angle),cos(angle))
        across=tangent(along)
    }
    func reach(_ section: Section, _ axis: V) -> Double {
        abs(dot2(across,axis))*section.halfWidth+abs(dot2(along,axis))*section.halfLength
    }
    // Extreme support point against a barrier. At an exactly parallel
    // surface the centre of the touching face avoids a false corner torque.
    func support(_ normal: V) -> V {
        let cx=dot2(across,normal), cz=dot2(along,normal)
        var result=V.zero, maximum = -Double.infinity
        for p in chassis {
            let x = abs(cx)<0.001 ? 0:copysign(p.halfWidth,cx)
            let z = p.z + (abs(cz)<0.001 ? 0:copysign(p.halfLength,cz))
            let projected=cx*x+cz*z
            if projected>maximum {
                maximum=projected; result=x*across+z*along
            }
        }
        return result
    }
}

private struct Contact {
    let normal, point: V
    let depth: Double
}

// Test the four separating axes in one common tangent plane. Resolve a
// manifold once per pair, using the contact patch midpoint as moment arm.
private func intersect(_ a: Hull, _ b: Hull) -> Contact? {
    var hit: Contact?
    let axes = (a.across,a.along,b.across,b.along)
    for front in chassis {
        let ca=a.centre+a.along*front.z
        pieces: for back in chassis {
            let cb=b.centre+b.along*back.z
            let delta=cb-ca
            let radius=front.halfWidth+front.halfLength+back.halfWidth+back.halfLength
            if dot2(delta,delta)>radius*radius {continue}
            var depth=Double.infinity, normal=V.zero
            for i in 0..<4 {
                let axis=i<2 ? (i==0 ? axes.0:axes.1):(i==2 ? axes.2:axes.3)
                let side=dot2(delta,axis)
                let overlap=a.reach(front,axis)+b.reach(back,axis)-abs(side)
                if overlap<=0 { continue pieces }
                if overlap<depth {depth=overlap; normal=side<0 ? -axis:axis}
            }
            if let old=hit, depth<=old.depth {continue}
            let t=tangent(normal)
            let ra=a.reach(front,t), rb=b.reach(back,t)
            let ta=dot2(ca,t),tb=dot2(cb,t)
            let lateral=0.5*(max(ta-ra,tb-rb)+min(ta+ra,tb+rb))
            let surface=dot2(ca,normal)+a.reach(front,normal)-0.5*depth
            hit=Contact(normal:normal,point:surface*normal+lateral*t,depth:depth)
        }
    }
    return hit
}

final class Race {
    let cars = (0..<Grid.count).map { Car($0) }
    private(set) var generation: UInt64 = 0
    private(set) var time = 0.0
    private(set) var laps = 3
    private(set) var players = 1
    let track: Track
    var wetness = 0.0, setup = 0, compound = 0, gridPosition = 9, selection = 0
    var timeTrial = false
    private(set) var yellow = 0.0, safetyCar = 0.0
    private var yellowAt = 0.0, nextCaution = 0.0
    private var finishers = [Car]()
    private let length: Double
    private let yawInertia = 2.30
    private let speeds = [0.0, 27, 37.5, 47, 56.5, 65, 74, 82, 96]
    private let count: Int, step: Double
    private let straight:[Bool]
    private let splitLength:Double
    private var previousCrossing:Double?
    private let curvature: [Double], profile: [Double], racingLine: [Double]

    init(track: Track) {
        self.track = track
        length = track.length
        let n = Int(ceil(track.length * 0.5))
        count = n
        splitLength=track.length/ceil(track.length/50)
        let ds = track.length / Double(n)
        step = ds
        var turns = [Double](repeating: 0, count: n)
        var limits = turns, line = turns

        // Resolve tyre force limits with downforce. Propagate stopping distances
        // back around the entire circuit to plan braking across the finish line.
        for i in 0..<n {
            let d = Double(i) * ds
            let k = (track.bend(d - 6) + 2 * track.bend(d) + track.bend(d + 6)) * 0.25
            turns[i] = k
            limits[i] = sqrt(20 / max(0.00245, abs(k) - 0.0035))
        }
        for j in (0..<(2*n)).reversed() {
            let i = j % n, v = limits[(i+1) % n]
            limits[i] = min(limits[i], sqrt(v*v + 2*ds*(17 + 0.0016*v*v)))
        }
        // Turn in from the outside, clip the apex, then unwind the steering.
        for i in 0..<n {
            func turn(_ offset: Double) -> Double {
                let p = track.mod(Double(i) * ds + offset) / ds
                let j = min(Int(p), n - 1)
                return turns[j] + (p - Double(j)) * (turns[(j + 1) % n] - turns[j])
            }
            let local = (turn(-17) + turns[i] + turn(17)) / 3
            let target = 300 * local - 175 * turn(95) - 122 * turn(-90)
            line[i] = min(3.8, max(-3.8, target))
        }
        // Declare fixed low-drag zones on the straight sections only.
        // Close the wings before turn-in even if the driver misses the brake.
        straight=(0..<n).map { i in
            for k in -10...30 where abs(turns[(i+k+n)%n])>0.0018 {return false}
            return true
        }
        curvature = turns
        profile = limits
        racingLine = line
        finishers.reserveCapacity(cars.count)
        reset(1)
    }

    func reset(_ players: Int, _ laps: Int = 3) {
        self.players = min(cars.count, max(0, players))
        self.laps = max(1, laps)
        generation &+= 1
        time = 0; yellow = 0; safetyCar = 0; nextCaution = 0
        finishers.removeAll(keepingCapacity: true)
        track.clearWater()
        previousCrossing=nil
        // Mix the team-mates within each performance group. A tiny,
        // reproducible circuit-specific offset changes their relative order.
        // Neither the order nor the pace is a real qualifying result.
        func seed(_ car:Car)->Double {
            let entry=Grid.index(car.i,selection)
            return Double(entry/2)*2.0 + sin(Double(entry*13+track.circuit*37)*1.91)*4
        }
        let pole=min(cars.count,max(1,gridPosition))
        let ordered=cars.dropFirst(2).sorted {seed($0)<seed($1)}
        var grid=[Int](repeating:0,count:cars.count)
        grid[0]=pole
        grid[1]=pole==10 ? 9:10
        var slot=1
        for car in ordered {
            while slot==pole || slot==grid[1] {slot+=1}
            grid[car.i]=slot
            slot+=1
        }
        for car in cars {
            car.reset(grid:grid[car.i])
            service(car)
        }
    }

    func requestPit(_ index: Int) {
        guard !timeTrial, (0..<players).contains(index) else { return }
        let car = cars[index]
        if !car.inPit && car.finish==0 {car.pitRequested.toggle()}
    }

    private func service(_ car: Car) {
        let remaining = max(0, Double(laps)*length-car.d)
        let wet = wetness>0.53
        let automatic = wet ? 3 : (remaining>12500 ? 2:1)
        if car.i<players {
            car.compound = (1...3).contains(compound) ? compound:automatic
        } else {
            car.compound = !wet && remaining>7300 && car.aggression<0.5 ? 2:automatic
        }
        var tyre = Tyre()
        tyre.temperature = car.compound==3 ? 61 : (car.compound==2 ? 83:78)
        for i in 0..<4 {
            if car.inPit {tyre.brakeTemperature=car.tyres[i].brakeTemperature}
            car.tyres[i]=tyre
        }
        // The full fuel load is set on the grid. Service does not refuel.
        if !car.inPit {car.fuel=min(110,1.35+remaining*0.00051)}
        car.strike = .zero; car.damage = 0; car.wingDamage = 0; car.engineDamage = 0
    }

    private func clamp(_ x: Double, _ lo: Double = 0, _ hi: Double = 1) -> Double {
        min(hi, max(lo, x))
    }

    private func gap(_ a: Car, _ b: Car) -> Double {
        let diff = b.d - a.d
        return diff - (diff / length).rounded() * length
    }

    private func sample(_ table: [Double], _ d: Double) -> Double {
        let p = (d - floor(d / length) * length) / step
        let i = min(count - 1, max(0, Int(p)))
        return table[i] + (p - Double(i)) * (table[(i + 1) % count] - table[i])
    }

    func speedLimit(_ d: Double) -> Double {
        let rain = clamp(wetness)
        let corner = clamp(abs(sample(curvature,d))*95)
        return sample(profile,d) * (1 - rain*(0.074+0.076*corner))
    }

    // A pit request transfers control only on the approach to the service
    // strip. Keep the same tyre forces and steering during entry and exit.
    private func pitStrategy(_ car: Car, _ dt: Double) {
        guard !timeTrial else {return}
        if car.finish>0 {
            if car.d>=car.pitExit {car.inPit=false}
            return
        }
        if !car.inPit {
            if car.i>=players {
                let tyres = car.wear>0.73 || (wetness>0.68 && car.compound != 3)
                    || (wetness<0.18 && car.compound == 3)
                car.pitRequested = car.lap<laps && (car.damage>0.42 || car.puncture || tyres)
            }
            let approach = length-track.mod(car.d)
            guard car.pitRequested, car.d>0, approach<=220 && approach>=175 else { return }
            let line = car.d + approach
            car.inPit = true; car.pitDone = false; car.pitRequested = false
            car.stopAt = line-Double(80-8*(Grid.index(car.i,selection)/2))
            car.pitExit = line+150
        }
        if car.pitDone {
            if car.d>=car.pitExit {car.inPit=false}
        } else if car.pitTime>0 {
            car.pitTime = max(0,car.pitTime-dt)
            if car.pitTime==0 {
                service(car)
                car.pitDone = true; car.stops += 1; car.penalty = 0
            }
        } else if car.stopAt-car.d<0.28 && car.v<0.7 {
            car.pitTime = 2.32 + 2.5*car.wingDamage + 4*car.damage + car.penalty
        }
    }

    private func pitControl(_ car: Car) -> Double {
        let pitSide:Double = track.circuit==3 ? -1:1
        let distance = car.stopAt - car.d
        let transit = 60.0/3.6
        var speed = transit
        if !car.pitDone {
            let braking = max(0,car.pitExit-car.d-275)
            let limit = sqrt(transit*transit+2*braking*16)
            // The final corner on the hill and harbour courses overlaps
            // entry. A pit limiter alone would miss the braking point.
            let approach = 0.79*speedLimit(car.d+0.21*car.v)
            speed = min(approach,limit,sqrt(17*max(0,distance-0.15)))
            if car.pitTime>0 {speed=0}
        }
        let release = clamp((car.d-car.pitExit+127)/114)
        let entryProgress = clamp((car.d-car.pitExit+365)/110)
        var target = 1.9+7.65*entryProgress-5.8*release
        if car.pitDone && release>0 {
            let busy = cars.contains { other in
                guard other !== car, !other.inPit, other.finish==0, other.x*pitSide>2 else {return false}
                let separation = gap(car,other)
                return separation > -max(12,0.5*(other.v-car.v)) && separation < 8
            }
            if busy { target=9.55 }
            speed += release*40
        }
        // Reserve a slot before the service strip narrows to one lane.
        // Following just the nearest car in the same lane causes side by
        // side arrivals to converge on the same patch during a rain stop.
        for other in cars where other !== car && other.inPit {
            let gap = gap(car,other)
            guard gap>0 || (gap==0 && other.i<car.i) else {continue}
            let room = gap-7.4-0.22*car.v
            let approach = sqrt(max(0,other.v*other.v+17*room))
            speed=min(speed,approach)
        }
        car.boosting = false
        car.throttle = clamp((speed-car.v)*0.55)
        car.brake = car.pitTime>0 ? 1 : clamp((car.v-speed+0.32)*0.45)
        var lane=target*pitSide
        for other in cars where other !== car && other.inPit {
            let ahead=gap(other,car)
            if ahead>=0 && ahead<6.3 && abs(other.x-car.x)<3.05 {
                // Do not turn across a trailing driver's front wing when
                // two arrivals are still side by side at the merge.
                let separation=copysign(2.75,car.x-other.x)
                lane = separation>0 ? max(lane,other.x+separation):min(lane,other.x+separation)
            }
        }
        let direction = clamp((lane-car.x)*1.7,-4.3,5)
        car.turn = direction/10
        return direction
    }

    // Use a short prediction horizon for side-by-side cars and a longer
    // braking horizon for cars ahead. Never change lane through an overlap.
    private func ai(_ r: Car, _ dt: Double) -> Double {
        let brakingPoint = r.d+2.5+r.v*(0.19-r.aggression*0.065)
        let bend = sample(curvature,r.d+max(25,0.85*r.v))
        let tyreFactor = max(0.75,1-0.13*r.wear*r.wear-0.16*r.damage)
        let slickRain = r.compound != 3 ? clamp((wetness-0.19)*1.5):0
        var target = speedLimit(brakingPoint) * r.pace * tyreFactor * (1-0.156*slickRain)
        let lane = sample(racingLine,r.d+r.v*0.3)
        var line = lane + 0.45 * sin(0.007*r.d + Double(r.i)*3.5)
        if r.finish>0 {target = min(42,target)}
        if wetness>0.25 {
            let d = r.d+max(4,r.v*0.35)
            var driest = track.water(d,line,wetness)
            let start = line
            for delta in [-1.45,1.45] {
                let available = track.water(d,start+delta,wetness)
                if available+0.09<driest {line=start+delta; driest=available}
            }
        }
        let toEntry=length-track.mod(r.d)-220
        let boxing=r.pitRequested && toEntry>=0 && toEntry<350
        if boxing {
            // Sort the queue before the pit entrance. The in-lap still
            // follows the natural line around the final turn.
            let entrySide:Double=track.circuit==3 ? -1:1
            line+=(entrySide*3.4-line)*clamp((160-toEntry)/115)
            target=min(target,sqrt(25*25+2*10*toEntry))
            r.passTime=0
        }
        var low = -6.0, high=6.0
        var minSide = -5.3, maxSide=5.3
        var left=true, right=true, defending=false
        var nearest=80.0, rival:Car?
        let k=sample(curvature,r.d)
        let bendWeight=clamp(max(abs(k),abs(bend))*82)
        for b in cars where r !== b && (r.finish > 0) == (b.finish > 0) {
            let dz=gap(r,b)
            guard dz > -22 && dz<110 else {continue}
            let dx=b.x-r.x, sep=abs(dx)
            if dz>0 && dz<nearest && sep<2.65 {nearest=dz;rival=b}
            if dz < -8 && b.v>r.v+1.5 && abs(bend)>0.006 && sep<3.5 {defending=true}
            let sideClearance=2.68+0.5*bendWeight
            if dz > -13 && dz < 18 {
                if dx>0 && dx<5.6 {left=false}
                if dx<0 && dx > -5.6 {right=false}
            }
            let horizon=dz+(b.v-r.v)*0.38
            if min(abs(dz),abs(horizon)) < 9.4 && sep>1.55 && sep<8 {
                let sideLimit=b.x+0.17*b.vx-copysign(sideClearance,dx)
                if dx>0 {
                    high=min(high,sideLimit)
                    maxSide=min(maxSide,(sideLimit-r.x)*2.8+min(0,b.vx)*0.52)
                } else {
                    low=max(low,sideLimit)
                    minSide=max(minSide,(sideLimit-r.x)*2.8+max(0,b.vx)*0.52)
                }
            }
        }
        if defending && r.passTime<=0 {line += copysign(1.3*r.aggression,bend)}
        r.passTime -= dt
        if let b=rival, nearest < 24+max(0,r.v-b.v)*0.97 {
            let stalled = b.v<6 && time>4 || b.skidding
            let canPass = stalled || (safetyCar==0 && yellow==0 && r.v>16 && abs(k)<0.004 &&
                            abs(bend)<0.006 && r.v>b.v+0.65 && target>b.v+1.5)
            if r.passTime<=0 && canPass && (!boxing || stalled) {
                left=(left || stalled) && b.x<2.8
                right=(right || stalled) && b.x > -2.8
                if left || right {
                    let preferLeft=abs(b.x-r.x)>0.3 ? b.x<r.x:b.x<0
                    r.pass=left && (!right || preferLeft) ? 1:-1
                    r.passTime=1.65+r.aggression
                    r.obstacle=b.i
                }
            }
        }
        if r.passTime>0 {
            let b=cars[r.obstacle]
            line=clamp(b.x+r.pass*3.5,-5.6,5.6)
            if gap(r,b) < -9 || gap(r,b)>70 {r.passTime=0}
        } else if r.d<160 && time<9 {
            line=r.x>=0 ? 2.6:-2.6
        }
        if low>high {line=0.5*(low+high)} else {line=clamp(line,low,high)}
        line=clamp(line,-6.2,6.2)
        var desired=(line-r.x)*1.7
        if minSide>maxSide {desired=(minSide+maxSide)*0.5}
        else {desired=clamp(desired,minSide,maxSide)}
        desired=clamp(desired,-6,6)

        // Brake before the squeeze point rather than trusting today's
        // lateral separation to stay constant through the corner.
        for b in cars where r !== b && (r.finish>0)==(b.finish>0) {
            let dz=gap(r,b)
            guard dz>0 && dz<110 else {continue}
            let dx=b.x-r.x
            let predicted=dx+0.32*(b.vx-desired)
            let clearance=2.25+0.59*bendWeight
            if abs(dx)>clearance && abs(predicted)>clearance && dx*predicted>0 {continue}
            if abs(dx)>1.9 && dz<5.9 {continue}
            let gapTarget=(boxing ? 12.5:7.85)+0.092*r.v+2.35*bendWeight
            let room=dz*max(0.65,1-k*0.5*(b.x+r.x))-gapTarget
            let coast=b.v+room*0.72
            let brake=sqrt(max(0,b.v*b.v+2*(14-4*slickRain)*max(0,room)))
            let follow=room>0 ? min(coast,brake):b.v+room*1.3
            target=min(target,max(b.v<5 ? 3.5:0,follow))
        }
        let gas = time<r.reaction ? 0:clamp((target-r.v+0.8)*0.34)
        r.throttle += (gas-r.throttle)*min(1,dt*15)
        r.brake = clamp((r.v-target)*0.35)
        r.turn = clamp(desired/9,-1,1)
        r.boosting = r.boost>0.01 && r.passTime>0 && gas>0.85 && target>68
        return desired
    }

    // Sprung mass and four separate unsprung contacts. Wheel offsets are
    // relative to a tangent plane so the renderer applies the grade only once.
    // The small amount of droop on a crest is limited by the travel stops.
    private func suspension(_ r: Car, _ dt: Double, _ bank: Double, _ grade: Double,
                            _ downforce: Double, _ mass: Double) -> SIMD4<Double> {
        let base = track.road(r.d,r.x), a = r.yaw+r.spin
        let c = cos(a), s = sin(a), v = r.v
        var available = SIMD4<Double>.zero
        var kerb = 0.0, water = 0.0
        for i in 0..<4 {
            let front = i%2==0
            let x = (i<2 ? -1.0:1.0)*(front ? 0.81:0.76), z = front ? 1.74 : -1.66
            let lateral = c*x+s*z, along = c*z-s*x
            let d = r.d+along, offset = r.x+lateral
            let plane = base + grade*along + bank*lateral
            let patch = track.height(d,offset)
            var tyre = r.tyres[i]
            let rimDrop = tyre.punctured ? 0.052:0
            let surface = clamp(patch-plane-rimDrop,-0.13,0.13)
            // The tyre may lose contact coming off the high side of a kerb.
            let old = r.wheelLift[i]
            let free = old+dt*(r.wheelVelocity[i]-dt*135)
            let lift = max(surface,min(free,0.105))
            r.wheelLift[i] = lift
            r.wheelVelocity[i] = clamp((lift-old)/dt,-2.8,1.5)
            let travel = lift-(r.heave+x*r.roll-z*r.pitch)
            let speed = r.wheelVelocity[i]-(r.heaveRate+x*r.rollRate-z*r.pitchRate)
            tyre.compression = travel
            let staticLoad = (front ? 0.245:0.255)*9.81
            let aeroLoad = (front ? 0.227:0.273)*downforce
            let loadTransfer = r.longitudinal*(front ? -0.040:0.040)
                + r.lateral*(i<2 ? 0.079 : -0.079)
            let spring = clamp((travel-rimDrop*0.12)*27+speed*0.46,-2.6,2.6)
            let weight = staticLoad+aeroLoad+loadTransfer+spring
            tyre.load = lift > surface+0.0003 ? 0 : mass*max(0.0,weight)
            tyre.water = track.water(d,offset,wetness)
            water += tyre.water
            let edgeDistance = abs(offset)
            let rock = clamp((edgeDistance-7.11)*8)*clamp((8.50-edgeDistance)*8)*track.kerb(d,offset)
            kerb = max(kerb,rock)
            let runningWide = r.inPit ? 0:clamp((edgeDistance-7.15)*0.83)
            let loose = track.circuit==3 && !r.inPit ? clamp((edgeDistance-9.7)*1.6)*(1-track.apron(d,offset)):0
            let gravel = loose>0 ? track.gravel(d,offset):0.0
            let gradeGrip = 1-0.19*runningWide-0.09*rock-loose*(0.24+gravel*0.14)
            // A pneumatic tyre that runs hot builds pressure and gradually
            // loses its optimum contact area. Gauge pressure excludes 1 atm.
            let optimum = r.compound==3 ? 68.0 : (r.compound==2 ? 101:92)
            tyre.pressure = tyre.punctured ? 3.0 : (front ? 38.6:36.4)*(tyre.temperature+273.15)/(optimum+273.15)-14.7
            let mismatch = abs(tyre.temperature-optimum)
            let thermal = 1-0.23*clamp((mismatch-9)/52)
            let pressure = 1-0.072*clamp(abs(tyre.pressure-(front ? 23.9:21.7))*0.22)
            let tread = 1-0.085*tyre.wear-0.21*pow(tyre.wear,4)
            let dry = r.compound==3 ? 0.86: (r.compound==2 ? 0.972:1.03)
            let aquaplane = clamp((v-33)/48)*tyre.water*tyre.water
            let film = r.compound==3 ? 1-tyre.water*0.096-aquaplane*0.07
                                      : 1-tyre.water*0.40-aquaplane*0.24
            let grip = dry*thermal*pressure*tread*film*gradeGrip
            let sensitivity = clamp(1.04-0.010*tyre.load/mass,0.82,1.02)
            let condition = tyre.punctured ? 0.24:1-0.28*tyre.suspensionDamage
            available[i] = tyre.load/mass*2.06*grip*sensitivity*condition
            r.tyres[i] = tyre
        }
        r.curb += (kerb-r.curb)*min(1,dt*26)
        r.wet = water*0.25
        let h = r.wheelLift
        let road = (h[0]+h[1]+h[2]+h[3])*0.25
        let side = ((h[2]+h[3])-(h[0]+h[1]))/3.28
        let nose = ((h[1]+h[3])-(h[0]+h[2]))/7.2
        // Couple spring rates and damping by axle. Integrating velocities
        // before positions is stable at the 120 Hz fixed simulation rate.
        let firm = setup==1 && r.i<players
        let springRate = firm ? 890.0:730.0
        let vertical = road - min(0.021,downforce*0.00113)
        let roll = side*0.78+clamp(r.lateral*(firm ? 0.00043:0.00058),-0.026,0.026)
        let pitch = nose-r.longitudinal*0.00046
        r.heaveRate += dt*(springRate*(vertical-r.heave)-41*r.heaveRate)
        r.rollRate += dt*(600*(roll-r.roll)-37*r.rollRate)
        r.pitchRate += dt*(490*(pitch-r.pitch)-33*r.pitchRate)
        r.heave = clamp(r.heave+dt*r.heaveRate,-0.055,0.115)
        r.roll = clamp(r.roll+dt*r.rollRate,-0.085,0.085)
        r.pitch = clamp(r.pitch+dt*r.pitchRate,-0.055,0.055)
        return available
    }

    // Tyre slip, rotational speed and thermal state are integrated per patch.
    // A locked front and a spinning driven rear should leave different traces
    // even at the same vehicle speed.
    private func tyreResponse(_ car: Car, _ i: Int, _ dt: Double, _ normalSpeed: Double,
                              _ longitudinal: Double, _ lateral: Double, _ alpha: Double,
                              _ load: Double, _ excess: Double) {
        var t = car.tyres[i]
        let front = i%2==0
        let utilisation = min(1,hypot(longitudinal,lateral)/max(0.15,load))
        let driving = longitudinal>0 && !front
        let rolling = clamp(normalSpeed*0.17)
        let loss = clamp(abs(excess)/max(1.8,load))*rolling*clamp(load*0.5)
        let sign = driving ? 1.0 : -1.0
        let input = sign*(0.072*abs(longitudinal)/max(0.1,load)+loss*(driving ? 0.75:0.96))
        t.slip += (clamp(input,-1,1)-t.slip)*min(1,dt*35)
        t.slipAngle = alpha
        let slip = clamp(abs(alpha)*5.6+0.78*abs(t.slip))
        let radius = t.punctured ? 0.308:0.36
        car.wheelSpeed[i] = max(0,normalSpeed*(1+t.slip))/radius
        if driving {car.tractionLoss=max(car.tractionLoss,loss)}
        if longitudinal<0 {car.lockup=max(car.lockup,loss)}
        let work = max(0,-longitudinal)*normalSpeed
        t.brakeTemperature += dt*(0.44*work-(t.brakeTemperature-26)*(0.029+normalSpeed*0.00083+t.water*0.12))
        let friction = 0.83 + 1.98*slip*utilisation + loss*1.68
        let rollingHeat = (front ? 1:1.02)*normalSpeed*friction*0.017
        let cooling = (0.010+normalSpeed*0.00025)*(1+0.58*t.water)
        let ambient = 32-8*t.water
        let heat = rollingHeat+max(0,t.brakeTemperature-145)*0.00115
        t.temperature = clamp(t.temperature+dt*(heat-(t.temperature-ambient)*cooling),ambient,165)
        let abrasion = car.compound==3 ? 0.95+1.2*(1-t.water): (car.compound==2 ? 0.61:1.0)
        let highTemp = clamp((t.temperature-112)/32)
        let scrub = 0.45 + 0.64*utilisation*slip + 1.2*loss + 0.87*highTemp
        t.wear = clamp(t.wear + normalSpeed*dt*abrasion*scrub*0.000057)
        if t.wear>=1 && loss>0.85 {t.punctured=true}
        car.tyres[i] = t
    }

    private func controls(_ r: Car, _ dt: Double, _ input: DriverInput, _ lateral: Double, _ excess: Double) -> Double {
        if r.inPit {return pitControl(r)}
        if r.i>=players || r.finish>0 {return ai(r,dt)}
        let brake = clamp(input.brake)
        let gas = clamp(input.gas)*(1-brake)
        let wheel = clamp(input.steer,-1,1)
        r.throttle += (gas-r.throttle)*min(1,dt*18)
        r.brake += (brake-r.brake)*min(1,dt*25)
        r.turn += (wheel-r.turn)*min(1,dt*(wheel==0 ? 24:14))
        r.boosting = input.boost && gas>0.5 && r.boost>0.001 && (r.boosting || r.boost>0.04) && r.v>7
        // Road-following assist supplies a feed-forward steering demand.
        // It cannot create grip: both axles still saturate under combined load.
        let steer = min(r.v*0.57,9+0.048*r.v)*(1-0.39*clamp(excess/29))
        let outward = 0.17*max(0,abs(lateral)-5)+0.32*excess
        return r.turn*steer*(1-0.36*r.understeer)-copysign(min(21,outward),lateral)
    }

    private func advance(_ r: Car, _ dt: Double, _ input: DriverInput) {
        let v=r.v, x=abs(r.x)
        let human = r.i<players && r.finish==0
        let k = sample(curvature,r.d)
        let radiusFactor = max(0.42,1-k*r.x)
        let bank = track.bank(r.d), grade = track.grade(r.d)
        let lateral = k*v*v/radiusFactor
        let off = r.inPit ? 0:clamp((x-7.2)/1.7)
        r.previousD=r.d
        r.impact=max(0,r.impact-dt*3.8)
        r.shift=max(0,r.shift-dt*9)
        r.draft=0
        if !timeTrial {
            for b in cars where r !== b && b.finish==0 {
                let dz = gap(r,b)
                if dz>4 && dz<55 {
                    r.draft=max(r.draft,(1-dz/55)*clamp(1-abs(r.x-b.x)/3))
                }
            }
        }
        let zone=straight[min(count-1,Int(track.mod(r.d)/step))]
        let open = zone && wetness<0.6 && !r.skidding && !r.inPit && safetyCar==0
            && yellow==0 && v>30 && r.brake<0.02 && input.brake<0.02 && abs(r.steerAngle)<0.08
        r.activeAero=clamp(r.activeAero+dt*(open ? 5.0:-9.0))
        let mass=768+r.fuel
        let trim = human ? setup : (r.aggression>0.79 ? 2:0)
        let wing = trim==1 ? 1.135:(trim==2 ? 0.885:1)
        let aero=wing*(1-0.33*r.activeAero)*(1-0.30*r.wingDamage)*(1-0.127*r.draft)
        let downforce = 0.00206*v*v*aero*800/mass
        let limit = suspension(r,dt,bank,grade,downforce,mass)
        let grip = max(4,limit[0]+limit[1]+limit[2]+limit[3])
        let excess = max(0,abs(lateral+9.81*bank)-grip)
        let slide = clamp((excess-3)/13)
        r.understeer += (slide-r.understeer)*min(1,dt*(slide>r.understeer ? 8:1.6))
        pitStrategy(r,dt)
        var desired = controls(r,dt,input,lateral,excess)
        let side = copysign(1.0,r.x)
        let edge = track.barrier(r.d,side)-0.95
        r.releaseTime=max(0,r.releaseTime-dt)
        // A wide line or a light steering input isn't a collision. For
        // players, help clear the barrier only after actual contact.
        if human && x<=6.8 {r.releaseTime=0}
        let wallAssist = human ? clamp(r.releaseTime*3)*(1-clamp(abs(input.steer)*10))
                             : (abs(r.turn)<0.18 ? 1.0:0.0)
        if !r.inPit && x>6.8 && wallAssist>0 {
            let clear = min(3.0,0.17*v)*clamp((x-6.8)*0.6)
            desired -= side*wallAssist*max(0,side*desired+clear)
        } else if x>edge-1.43 && r.releaseTime>0 && !human {
            let push = min(2.5,v*0.17)*min(1,r.releaseTime*5)*clamp((x-9.25)*2)
            desired=side*min(side*desired,-push)
        } else if x>edge-0.18 && side*desired>0 {
            desired *= clamp((edge-x)/0.18)
        }
        if (yellow>0 || safetyCar>0) && !r.inPit {
            let delta=yellowAt-r.d
            let sector=delta-(delta/length).rounded()*length
            if safetyCar>0 || (sector > -45 && sector<125) {
                let cap = safetyCar>0 ? 29.0:42.0
                r.boosting=false
                let limiter=clamp((v-cap+1.2)*0.72)
                r.throttle *= 1-limiter
                r.brake=max(r.brake,clamp((v-cap)*0.08,0,0.5))
            }
        }
        let spinning = r.skidding
        if spinning {
            r.boosting=false; r.throttle=0; r.brake=max(0.57,r.brake)
            desired=0
        }
        r.braking=r.brake>0.1
        // ERS battery capacity 4 MJ, limited by motor power at each wheel.
        // The hybrid baseline is included in the engine map. This reserve
        // models discretionary Boost and additional Overtake deployment.
        let harvestCap=(timeTrial ? 7.0:8.0)+(r.overtake ? 0.5:0)
        let potential=v*mass*max(0,-r.longitudinal)*0.47*r.brake
        let headroom=min((1-r.boost)*4000000,harvestCap*1000000-r.harvested)
        let recovery=min(350000,potential,max(0,headroom/dt))
        r.harvested+=recovery*dt
        let cutoff=r.overtake ? 355.0:345.0
        let taper=clamp((cutoff-v*3.6)/(r.overtake ? 12:35))
        let powerLimit=zone ? 350000.0:250000.0
        let reserve=min(150000.0,powerLimit-200000)*taper
        let electric = r.boosting ? min(reserve,r.boost*4000000/dt):0
        r.boost=clamp(r.boost+dt*(recovery-electric)/4000000)
        let power = min(12.3+0.065*v,844/max(v,1))*800/mass
        let engine = (1-0.28*r.engineDamage)*(r.fuel>0 ? 1.0:0.47)
        let torque = r.throttle*(power*engine+electric/mass/max(26,v))*(r.shift>0.45 ? 0.32:1)
        let drive = torque*(human ? 1-0.75*r.understeer:r.pace*0.99)
        let decel = r.brake*(17+0.0029*v*v)
        let drag = 0.74+0.00095*v*v*(0.53+0.47*wing+0.16*r.damage)*(1-0.23*r.draft)*(1-0.195*r.activeAero)
        let trap = track.circuit==3 && !r.inPit ? clamp((x-9.7)*0.88)*track.gravel(r.d,r.x)*(1-track.apron(r.d,r.x)):0
        let scrubLoss = trap*min(4.5,0.078*v)+14*r.understeer*clamp(v/35)+off*(0.44+0.073*v)+min(28,1.05*excess)
        if r.pitTime==0 && !timeTrial {
            r.fuel=max(0,r.fuel-dt*(0.0004+0.021*r.throttle*r.rpm))
        }

        // Convert the steering assist's requested lateral acceleration to
        // a yaw rate and a front rack angle. Actual tyre slip follows from
        // the individual contact velocities, including the yaw moment arm.
        let speed=max(v,12), roadRate=k*v/radiusFactor
        let motion=atan2(r.vx,max(7,sqrt(max(0,v*v-r.vx*r.vx))))
        // At racing speeds the tyres and yaw response lag the steering
        // rack. Trying to cancel the whole sideways velocity in 116 ms
        // on release saturated the opposite lock and overshot the line.
        // Blend to a 310 ms response, keeping the bend and bank terms intact.
        let racing = human && !r.inPit ? clamp((v-12)/25):0
        let response = 8.6 - 5.4*racing*racing*(3-2*racing)
        let aim=clamp(lateral+9.81*bank+(desired-r.vx)*response,-grip,grip)
        let targetRate=aim/speed
        let optimum=tan(asin(clamp(aim/grip,-0.98,0.98))/1.46)/10.2
        let relativeYaw=motion+0.89*optimum-1.66*targetRate/speed
        let steerLimit=0.47-0.28*clamp(v*0.022)
        let drift=r.yaw-motion
        let counter=copysign(clamp((abs(drift)-0.135)*0.65,0,0.12),drift)
        let correction=0.085*(targetRate-r.yawRate)+0.49*(relativeYaw-r.yaw)
        let steering=3.4*targetRate/speed+correction-counter
        let rack=spinning ? r.turn*0.34 : clamp(steering,-steerLimit,steerLimit)
        r.steerAngle += clamp((rack-r.steerAngle)*(1-exp(-dt*39)),-4.2*dt,4.2*dt)
        // Limited slip differential and front brake bias. A free wheel
        // cannot take unlimited torque away from the loaded side.
        let diff=trim==2 ? 0.59:0.39
        let rightBias=clamp(0.5+diff*(limit[1]-limit[3])/max(1,limit[1]+limit[3]),0.29,0.71)
        let brakeBias=trim==2 ? 0.59:(trim==1 ? 0.55:0.57)
        let heading=r.yaw+r.spin
        let centreVelocity=rotate2(roadVelocity(r),-heading)
        let rotation=angularSpeed(r)
        var ax=0.0, ay=0.0, moment=0.0, slip=0.0
        r.tractionLoss=0; r.lockup=0
        for i in 0..<4 {
            let isFront=i%2==0
            let arm=V((i<2 ? -1.0:1.0)*(isFront ? 0.81:0.76),isFront ? 1.74:-1.66)
            let windup=r.tyres[i].suspensionDamage*(i<2 ? 1:-1)*0.021
            // Ackermann steering increases the angle of the inside wheel.
            let angle=isFront ? atan2(tan(r.steerAngle),1-arm.x*tan(r.steerAngle)/3.4)+windup:windup
            let wheel=rotate2(centreVelocity+tangent(arm)*rotation,-angle)
            let alpha=atan2(-wheel.x,max(6.5,abs(wheel.y)))
            let relaxation=1-exp(-dt*max(19,abs(wheel.y)/0.43))
            let patch=r.tyres[i].patchAngle+(alpha-r.tyres[i].patchAngle)*relaxation
            r.tyres[i].patchAngle=patch
            let capacity=limit[i]
            let fade=1-0.39*clamp((r.tyres[i].brakeTemperature-925)/300)
            let braking=decel*(isFront ? brakeBias:1-brakeBias)*0.5*fade
            let propulsive=isFront ? 0:drive*(i<2 ? rightBias:1-rightBias)
            let requested=propulsive-copysign(braking,wheel.y)
            // Force peaks before a full slide. Combined braking and lateral
            // demand share the same footprint. A locking wheel loses bite.
            let curve=sin(1.52*atan(10.1*patch))
            let assist=spinning ? 0:0.29*(1-clamp((abs(patch)-0.12)*6))
            let effort=clamp(assist*aim/grip+(1-assist)*curve,-1,1)
            let maxLong=capacity*sqrt(max(0,1-0.78*effort*effort))
            let fx=clamp(requested,-maxLong,maxLong)
            let maxSide=sqrt(max(0,capacity*capacity-fx*fx))
            let skid=clamp((abs(r.tyres[i].slip)-0.15)*1.3)
            let fy=clamp(capacity*effort,-maxSide,maxSide)*(1-0.35*skid)
            let force=rotate2(V(fy,fx),angle)
            moment += dot2(tangent(arm),force)
            // Project onto and across the direction of motion. This accounts
            // for scrub when a loaded tyre slides, including during a spin.
            let local=rotate2(force,heading-motion)
            ax += local.y; ay += local.x
            slip += 0.25*abs(patch)
            tyreResponse(r,i,dt,abs(wheel.y),(wheel.y<0 ? -fx:fx),fy,patch,capacity,requested-fx)
            if wheel.y<0 {r.wheelSpeed[i] *= -1}
        }

        // The steering damper backs off when an axle breaks loose. A sharp
        // moment from a failed tyre or a locked rear can defeat the assist.
        let running=clamp((v-4)/13)
        let centring=53*(relativeYaw-r.yaw)+8.4*(targetRate-r.yawRate)
        let holding=1-0.63*clamp((abs(drift)-0.10)*5.7)
        let yawAcceleration=clamp(moment/yawInertia+centring*holding,-16,16)
        if spinning {
            r.yawRate += (roadRate-r.yawRate)*min(1,dt*12)
            r.yaw *= exp(-dt*7)
        } else {
            r.yawRate=clamp(r.yawRate+dt*yawAcceleration,-2.25,2.25)
            let step=(r.yawRate-roadRate)*running + (atan2(r.vx,16)-r.yaw)*(1-running)*12
            let bound=0.145+0.25*clamp((edge-x)*0.65)
            let yaw=clamp(r.yaw+dt*step,-bound,bound)
            r.yaw += clamp(yaw-r.yaw,-2.1*dt,2.1*dt)
            if abs(drift)>0.295 && abs(r.yawRate-roadRate)>1.62 && v>27 && x<6.2 &&
                (r.lockup>0.76 || r.puncture || r.tractionLoss>0.89) && !r.inPit {
                beginSlide(r,copysign(min(3.7,abs(drift)*8.4),drift))
            }
        }
        let gs=9.81*grade
        let slowing=scrubLoss+drag+(1-r.throttle)*1.65+gs
        let accel=(spinning ? min(0,ax):ax)-slowing
        r.longitudinal += (accel-r.longitudinal)*min(1,dt*14)
        r.lateral += (ay-r.lateral)*min(1,dt*16)
        r.v=clamp(v+dt*accel,0,98)
        let sideForce=ay-lateral-9.81*bank+sin(motion)*accel
        let correctionLowSpeed=clamp((desired-r.vx)*10,-grip,grip)
        let effective=running*sideForce+(1-running)*correctionLowSpeed
        r.vx=clamp(r.vx+dt*effective,-0.80*r.v,0.80*r.v)
        r.x += dt*r.vx
        r.d += dt*sqrt(max(0,r.v*r.v-r.vx*r.vx))/radiusFactor
        let sliding = max(slip*8-0.52,0.5*r.understeer)
        let sound = max(r.lockup,r.tractionLoss)+off*0.3+sliding
        r.slip=clamp(sound)*clamp(v*0.08)
        if r.shift<=0 {
            if r.gear<8 && r.v>speeds[r.gear] {
                r.gear += 1; r.shift=1
            } else if r.gear>1 && r.v<speeds[r.gear-1]-3.6 {
                r.gear -= 1; r.shift=1
            }
        }
        let revs=max(0.22+r.throttle*0.29,0.18*(r.wheelSpeed[1]+r.wheelSpeed[3])/speeds[r.gear])
        r.rpm=clamp(r.rpm+(revs-r.rpm)*min(1,dt*23))
    }

    // A yaw moment is generated by the offset of the contact patch from
    // the centre of gravity. The same impulse participates in the changes
    // in forward velocity, lateral velocity and angular momentum.
    private func inverseMass(_ car: Car) -> Double {
        car.pitTime>0 ? 0:1/(768+car.fuel)
    }

    private func roadVelocity(_ car:Car) -> V {
        V(car.vx,sqrt(max(0,car.v*car.v-car.vx*car.vx)))
    }

    private func angularSpeed(_ car:Car) -> Double {
        car.yawRate + (car.skidding ? car.spinVelocity:0)
    }

    private func beginSlide(_ car:Car, _ angular:Double) {
        car.skidding=true
        car.spinVelocity=clamp(angular,-3.95,3.95)
        car.slideTime=0
    }

    private func impart(_ car:Car, _ impulse:V, _ arm:V) {
        let m=inverseMass(car)
        guard m>0 else {return}
        let delta=m*impulse
        var velocity=roadVelocity(car)+delta
        // Reversing through a timing gate during a pile-up is not legal.
        velocity.y=max(0,velocity.y)
        car.v=clamp(hypot(velocity.x,velocity.y),0,98)
        car.vx=clamp(velocity.x,-car.v,car.v)
        let angular=dot2(tangent(arm),delta)/yawInertia
        if car.skidding {
            car.spinVelocity=clamp(car.spinVelocity+angular,-3.95,3.95)
        } else if abs(angular)>2.65 && car.v>12 && !car.inPit &&
            abs(car.x)+abs(car.vx)*0.2<track.barrier(car.d,car.x)-4 {
            beginSlide(car,angular)
        } else {
            car.yawRate=clamp(car.yawRate+angular,-2.15,2.15)
        }
        let local=rotate2(delta,-car.yaw-car.spin)
        car.pitchRate=clamp(car.pitchRate-local.y*0.018,-0.8,0.8)
        car.rollRate=clamp(car.rollRate+local.x*0.026,-1.18,1.18)
    }

    // Store the measured impulse's origin in body coordinates. Reporting an
    // impact and resolving a sustained scrape have separate lifetimes.
    private func register(_ r: Car, _ arm: V, _ normal:V, _ closing:Double,
                          _ energy:Double, _ kind:Int) {
        guard closing>1.4, r.finish==0, r.pitTime==0 else {return}
        r.impact=max(r.impact,clamp(closing/12))
        guard energy>0.8 && (time>=r.nextCollision || energy>(r.hit?.energy ?? 0)*2) else {return}
        let local=rotate2(arm,-r.yaw-r.spin)
        let nose=local.y>0
        let wheel=(local.x>0 ? 2:0)+(nose ? 0:1)
        let contact = CrashEvent(time:time,d:r.d,x:r.x,heading:r.yaw+r.spin,energy:energy,
                                 point:local,normal:normal,velocity:roadVelocity(r),kind:kind)
        r.hit=contact; r.nextCollision=time+0.24
        // Sliding work mostly becomes heat. A shallow scrape at high speed
        // should do less structural damage than a direct hit of equal work.
        let severity=clamp(sqrt(max(0,energy-1.7)/100))*clamp(closing/9,0.2,1)
        let side=abs(local.x)
        let wheelHit=clamp((side-0.44)*2)*clamp((2.7-abs(local.y))*1.4)
        let wingHit=clamp((abs(local.y)-1.46)*0.9)
        // Spread a central blow across the wing. A glancing hit stays on
        // the contact side, independent of total aerodynamic damage.
        let dent=Float(severity*(0.28+0.72*wingHit))
        let opposite=wheel ^ 2
        r.strike[wheel]=min(1,r.strike[wheel]+dent)
        r.strike[opposite]=min(1,r.strike[opposite]+dent*Float(clamp(1-side/0.95)))
        let suspension=clamp(r.tyres[wheel].suspensionDamage+severity*(0.29+0.67*wheelHit))
        r.tyres[wheel].suspensionDamage=suspension
        if suspension>0.79 && severity>0.36 && side>0.64 {r.tyres[wheel].punctured=true}
        r.damage=clamp(r.damage+severity*(0.15+0.27*severity))
        r.wingDamage=clamp(r.wingDamage+severity*(0.13+wingHit*(nose ? 0.86:0.58)))
        if !nose {r.engineDamage=clamp(r.engineDamage+severity*severity*0.53)}
        if !timeTrial && severity>0.36 && (time>nextCaution || yellow>0) {
            yellowAt=r.d; yellow=max(yellow,4.5)
            nextCaution=time+14
            if severity>0.83 {safetyCar=max(safetyCar,9.5)}
        }
    }

    private func impulse(_ a:Car, _ b:Car?, _ dir:V, _ armA:V, _ armB:V, _ turn:Double) {
        let ma=inverseMass(a), mb=b.map(inverseMass) ?? 0
        guard ma+mb>0 else {return}
        let va=rotate2(roadVelocity(a),-turn)+tangent(armA)*angularSpeed(a)
        let vb=b.map {rotate2(roadVelocity($0),turn)+tangent(armB)*angularSpeed($0)} ?? .zero
        let relative=va-vb
        let closing=dot2(relative,dir)
        guard closing>0 else {return}
        // Effective mass includes rotation about the two impact arms.
        let na=dot2(tangent(armA),dir), nb=dot2(tangent(armB),dir)
        let tangentDir=tangent(dir)
        let ta=dot2(tangent(armA),tangentDir), tb=dot2(tangent(armB),tangentDir)
        let inverseNormal=ma+mb+(ma*na*na+mb*nb*nb)/yawInertia
        let inverseTangent=ma+mb+(ma*ta*ta+mb*tb*tb)/yawInertia
        let crossTerm=(ma*na*ta+mb*nb*tb)/yawInertia
        let restitution=0.025+0.18*exp(-closing*0.075)
        let jn=closing*(1+restitution)/inverseNormal
        let rubbing=dot2(relative,tangentDir)-jn*crossTerm
        let film=b.map {0.5*(a.wet+$0.wet)} ?? a.wet
        let friction=(b==nil ? 0.32:0.028+0.20*exp(-closing*0.12))*(1-0.43*film)
        let jt=clamp(rubbing/inverseTangent,-friction*jn,friction*jn)
        let impulse=jn*dir+jt*tangentDir
        let work=0.5*jn*closing*(1-restitution)+jt*(rubbing-0.5*jt*inverseTangent)
        let kJ=max(0,work*0.001)
        let normalA=rotate2(dir,turn), localA=rotate2(armA,turn)
        if let b {
            let localB=rotate2(armB,-turn)
            if abs(dir.y)>0.77 && closing>17 && abs(a.x-b.x)<1.1 {
                let ahead=dir.y>0 ? b:a, behind=dir.y>0 ? a:b
                if time>=behind.nextCollision && ahead.v>6 && !ahead.skidding {behind.penalty+=2}
            }
            register(b,localB,rotate2(-dir,-turn),closing,kJ*mb/(ma+mb),0)
            impart(b,rotate2(impulse,-turn),localB)
        } else if closing>1.25 {
            a.releaseTime = a.i<players && a.finish==0 ? 2.0:0.48
        }
        register(a,localA,normalA,closing,kJ*ma/(ma+mb),b==nil ? 1:0)
        impart(a,rotate2(-impulse,turn),localA)
    }

    private func resolvePair(_ a:Car, _ b:Car) {
        let dx=b.x-a.x, dz=gap(a,b)
        if abs(dx)>6.4 || abs(dz)>9 {return}
        let k=sample(curvature,a.d+dz*0.5)
        let factor=max(0.42,1-k*0.5*(a.x+b.x))
        let relative=V(dx,dz*factor)
        if dot2(relative,relative)>40.96 {return}
        let turn=0.5*dz*k
        let first=Hull(.zero,a.yaw+a.spin-turn)
        let second=Hull(relative,b.yaw+b.spin+turn)
        guard let patch=intersect(first,second) else {return}
        // A wheel section can meet a wing's *inside* face when cars draw
        // alongside. Only an outward face can constrain the whole car.
        // Otherwise the overlapping pieces interlock at walking speed.
        let trapped=dot2(patch.normal,relative)<0 && abs(dx)>1.1 && abs(dz)<5.15
        let n=trapped ? V(copysign(1,dx),0):patch.normal
        impulse(a,b,n,patch.point,patch.point-relative,turn)
        // Correct only overlap accumulated since the last substep. A
        // stationary car in service is immovable. Any remaining overlap
        // between cars trapped against a wall is resolved on later ticks.
        let ma=inverseMass(a), mb=inverseMass(b)
        guard ma+mb>0 else {return}
        let depth=max(0,patch.depth-0.0015)
        let xa=rotate2(-n,turn), xb=rotate2(n,-turn)
        let sideways=min(depth,0.135)
        a.x += xa.x*sideways*ma/(ma+mb)
        b.x += xb.x*sideways*mb/(ma+mb)
        let along=min(depth/factor,0.63)
        if xa.y<0 && ma>0 {a.d=max(a.previousD,a.d+xa.y*along)}
        if xb.y<0 && mb>0 {b.d=max(b.previousD,b.d+xb.y*along)}
    }

    private func resolveBarrier(_ a:Car) {
        let side=copysign(1.0,a.x)
        let barrier=track.barrier(a.d,side)
        if abs(a.x)<barrier-4.5 {return}
        // A wall that closes across a runoff area can catch the leading
        // wing even when a car is tracking exactly parallel to the road.
        let slope=0.5*(track.barrier(a.d+1,side)-track.barrier(a.d-1,side))
        let normal=V(side,-slope)/hypot(1,slope)
        let body=Hull(.zero,a.yaw+a.spin)
        let arm=body.support(normal)
        let clearance=min(barrier-0.95,track.barrier(a.d+arm.y,side)-side*arm.x)
        if abs(a.x)>clearance {
            a.x=side*clearance
            let localSlope=(track.barrier(a.d+arm.y+1,side)-track.barrier(a.d+arm.y-1,side))*0.5
            let dir=V(side,-localSlope)/hypot(1,localSlope)
            impulse(a,nil,dir,arm,.zero,0)
        }
    }

    private func contacts() {
        for i in cars.indices where !timeTrial || i<players {
            let a=cars[i]
            if !timeTrial {
                for j in (i+1)..<cars.count {
                    let b=cars[j]
                    if (a.finish>0) != (b.finish>0) {continue}
                    resolvePair(a,b)
                }
            }
            resolveBarrier(a)
        }
    }

    private func settle(_ r: Car, _ dt: Double) {
        if r.skidding {
            // The initial rate is set by angular impulse. Rotation is free
            // until tyre scrub and countersteer slow it enough to regain
            // directional control. The shortest realignment may be either
            // forwards or backwards, with no angle wrap visible to replays.
            r.slideTime += dt
            let mu=(1-0.46*r.wet)*(1-0.28*r.wear)
            let counter=max(0,-r.turn*copysign(1,r.spinVelocity))
            let error=r.spin.remainder(dividingBy:2*Double.pi)
            let loose=r.slideTime<1.04 && abs(r.spinVelocity)>1.15
            if loose {
                let scrub=(1.20+counter*1.64+0.44*r.brake)*mu
                r.spinVelocity -= copysign(scrub*dt,r.spinVelocity)
            } else {
                let align=clamp(-error*6,-3.92,3.92)
                let authority=dt*(7+5.2*mu)
                r.spinVelocity += clamp(align-r.spinVelocity,-authority,authority)
            }
            r.spin += dt*r.spinVelocity
            if !loose && abs(error)<0.0008 && abs(r.spinVelocity)<0.01 {
                r.spin -= r.spin.remainder(dividingBy:2*Double.pi)
                r.spinVelocity=0; r.skidding=false
            }
        }
        if !timeTrial && !r.inPit && r.finish==0 && r.v>22 &&
            abs(r.x)>8.42 && r.x*track.bend(r.d)>0.05 {
            r.infringement += dt
            if r.infringement>0.82 {r.penalty+=1; r.infringement = -3}
        } else if r.infringement<0 {
            r.infringement=min(0,r.infringement+dt)
        } else {
            r.infringement=max(0,r.infringement-dt)
        }
        r.cameraSpeed += clamp((r.v-r.cameraSpeed)*(1-exp(-dt*9)),-125*dt,125*dt)
        let boostTarget=r.boosting ? 1.0:0.0
        r.boostBlend += (boostTarget-r.boostBlend)*(1-exp(-dt*10))
    }

    // Compare interpolated passage times at the most recent common timing
    // loop. Using current speed to convert distance into time is misleading
    // when one driver brakes into a hairpin while the other is still flat out.
    func gapSeconds(_ ahead:Car, _ behind:Car)->Double? {
        if ahead.finish>0 && behind.finish>0 {return max(0,behind.finish-ahead.finish)}
        let count=min(ahead.splits.count,behind.splits.count)
        guard count>0 else {return nil}
        let a=ahead.splits[count-1], b=behind.splits[count-1]
        guard a>=0 && b>=0 else {return nil}
        return max(0,b-a)
    }

    private func timing(_ r:Car, _ dt:Double) {
        let loop=Double(r.splits.count)*splitLength
        if r.d>=loop {
            // Manual positioning in a test or a flying start may skip gates.
            while Double(r.splits.count)*splitLength<r.previousD-0.000001 {r.splits.append(-1)}
            let mark=Double(r.splits.count)*splitLength
            if r.d>=mark {r.splits.append(time-clamp((r.d-mark)/max(0.001,r.d-r.previousD))*dt)}
        }
    }

    func tick(_ dt: Double, _ inputs: [DriverInput]) {
        guard dt>0 else {return}
        time += dt
        yellow=max(0,yellow-dt); safetyCar=max(0,safetyCar-dt)
        for r in cars where !timeTrial || r.i<players {
            if r.lastFrame==nil {r.cameraSpeed=r.v}
            r.lastFrame=RenderCar(r)
            advance(r,dt,r.i<inputs.count ? inputs[r.i] : DriverInput())
        }
        contacts()
        for r in cars where !timeTrial || r.i<players {
            settle(r,dt)
            if wetness>0.001 {track.displace(r.d,r.x,r.v,dt)}
        }
        var updateOrder = false
        var crossingCars=[Car]()
        for r in cars where r.finish==0 && (!timeTrial || r.i<players) {
            timing(r,dt)
            r.lapTime=max(0,time-r.lapStart)
            let line=Double(r.lap)*length
            if r.d>=line {
                let crossing = time-clamp((r.d-line)/max(0.001,r.d-r.previousD))*dt
                r.lastLap=crossing-r.lapStart
                r.bestLap=r.bestLap==0 ? r.lastLap:min(r.bestLap,r.lastLap)
                r.lapStart=crossing
                if r.lap==laps {
                    r.finish=crossing+r.penalty
                    r.lapTime=r.lastLap
                    finishers.append(r)
                    updateOrder=true
                } else {
                    if !timeTrial {crossingCars.append(r)}
                    r.harvested=0
                    r.lap += 1
                    r.lapTime=time-crossing
                }
            }
        }
        // At the detection line, compare interpolated crossing times, even
        // for a side-by-side finish occurring in the same physics update.
        if !crossingCars.isEmpty {
            crossingCars.sort { $0.lapStart<$1.lapStart }
            for car in crossingCars {
                car.overtake = !car.inPit && safetyCar==0 && yellow==0 &&
                    previousCrossing.map{car.lapStart-$0<=1} == true
                previousCrossing=car.lapStart
            }
        }
        if updateOrder {
            finishers.sort { $0.finish<$1.finish }
            for (index,r) in finishers.enumerated() {r.pos=index+1}
        }
        for r in cars {
            if timeTrial {r.place=1; continue}
            if r.pos>0 {r.place=r.pos; continue}
            var place=1
            for b in cars where b.finish>0 || b.d>r.d || (b.d==r.d && b.i<r.i) {place += 1}
            r.place=place
        }
    }
}
