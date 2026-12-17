import Foundation
import Metal
import simd

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("FAILED \(message)\n".utf8))
    exit(1)
}

let args = CommandLine.arguments
guard args.count == 1 || (3...4).contains(args.count),
      let width = Int(args.count > 1 ? args[1] : "1280"),
      let height = Int(args.count > 2 ? args[2] : "720"),
      let circuit = Int(args.count==4 ? args[3]:"0"), (0..<4).contains(circuit),
      width >= 10, width % 2 == 0, height >= 5 else {
    fail("usage: tests/run-renderer.sh [even-width height [circuit]]")
}
let track = Track(circuit)
let race = Race(track: track)
let renderer = try Renderer(track)
let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb,
    width: width, height: height, mipmapped: false)
descriptor.storageMode = .private
descriptor.usage = [.renderTarget, .shaderRead]
guard let surface = renderer.gpu.makeTexture(descriptor: descriptor) else {
    fail("cannot allocate \(width)x\(height) target")
}
let dt = 1.0 / 120
print("Offscreen Metal GPU times, circuit \(circuit), \(renderer.gpu.name), \(width)x\(height)")

// Match the application's --drive controls at the fixed physics timestep.
func pilot(_ car: Car) -> DriverInput {
    let limit = race.speedLimit(car.d)
    return DriverInput(gas: car.v < limit * 0.93 ? 1 : 0,
                       brake: car.v > limit * 0.97 ? 0.7 : 0,
                       steer: max(-1, min(1, track.bend(car.d+4)*car.v*car.v*0.014-car.x*0.17)))
}

func frame(_ players: Int, _ camera: Int) -> Double {
    autoreleasepool {
        let location = "players=\(players) camera=\(camera) distance=\(Int(race.cars[0].d))m"
        guard let buffer = renderer.queue.makeCommandBuffer() else { fail("no buffer at \(location)") }
        renderer.encode(surface: surface, cb: buffer, race: race, players: players, camera: camera,
                        selection: 0, time: race.time, dt: dt, lights: 0, aa: true)
        buffer.commit()
        buffer.waitUntilCompleted()
        guard buffer.status == .completed, buffer.error == nil else {
            fail("Metal at \(location) status=\(buffer.status.rawValue) \(String(describing: buffer.error))")
        }
        let ms = 1000 * (buffer.gpuEndTime - buffer.gpuStartTime)
        guard ms.isFinite, ms > 0 else { fail("invalid GPU timing at \(location)") }
        return ms
    }
}

func report(_ name: String, _ times: [Double]) {
    let t = times.sorted(), n = t.count
    guard n > 0 else { fail("no samples for \(name)") }
    let median = (t[(n-1)/2] + t[n/2]) * 0.5
    let p95 = t[Int(ceil(0.95 * Double(n))) - 1]
    print("\(name) \(n) frames " + String(format: "median %.3f ms, p95 %.3f ms", median, p95))
}

// Keep a fixed camera through each lap so the renderer can update its rolling
// probes normally. Exclude a checked warm-up frame from each timing sample.
func lap(_ players: Int, _ camera: Int) -> [Double] {
    race.reset(players, 1)
    _ = frame(players, camera)
    let drivers = race.cars.prefix(players)
    let lead = race.cars[0]
    var next = lead.d
    var samples = [Double]()
    while drivers.contains(where: { $0.finish == 0 }) {
        guard race.time < 240, drivers.allSatisfy({ $0.d.isFinite }) else {
            fail("lap stalled for \(players) players, camera \(camera)")
        }
        if lead.d >= next {
            samples.append(frame(players, camera))
            next += 30
        }
        race.tick(dt, drivers.map(pilot))
    }
    samples.append(frame(players, camera))
    return samples
}

// Exercise cornering with uneven callback times around the same 120 Hz clock.
// A renderer that only uses the latest simulation tick repeats some positions
// and advances two ticks on the following callback.
func checkMotion() {
    race.reset(1,1)
    var previous = [Pose?](repeating:nil,count:4)
    let car=race.cars[0]
    var count=0, accumulator=0.0, repeats=0
    var maxStep:Float=0
    for i in 0..<240*120 {
        let f=Double(i)
        accumulator += dt + 0.00042*(sin(f*1.35)-sin((f-1)*1.35))
        while accumulator>=dt {race.tick(dt,[pilot(car)]);accumulator-=dt}
        let c=car.sample(accumulator/dt)
        for mode in 0..<4 {
            let view=renderer.pose(c,false,mode,32.0/9.0,Float(f*dt))
            if let last=previous[mode], abs(track.bend(c.d))>0.008, c.v>15 {
                let step=simd_distance(view.eye,last.eye)
                if step<0.01 {repeats+=1}
                maxStep=max(maxStep,step)
                count+=1
            }
            previous[mode]=view
        }
        if car.finish>0 {break}
    }
    guard count>5000, repeats==0, maxStep<0.8 else {fail("corner motion: \(count) samples, \(repeats) repeated, \(maxStep) m peak")}
    print("Corners, \(count) camera samples, \(repeats) repeated, \(maxStep) m peak step")
}

// Check the lens stays on the track, including the chase boom at a wall.
func checkCrashes() {
    for scenario in ["left","right","rear","side"] {
        race.reset(2)
        let a=race.cars[0], b=race.cars[1]
        a.d=337; a.v=53; a.x=0
        b.d=405; b.v=51; b.x=0
        switch scenario {
        case "left","right":
            let sign:Double=scenario=="left" ? 1:-1
            a.x=(track.barrier(a.d,sign)-1.34)*sign; a.vx=11*sign
        case "rear": b.d=a.d+6.25; b.v=9
        default: b.d=a.d; b.x=2.27; b.v=a.v; a.vx=8; b.vx = -4
        }
        var hit=false
        var poses = [Pose?](repeating:nil,count:4)
        for i in 0..<110 {
            let old=a.d
            race.tick(dt,[DriverInput(),DriverInput()])
            if a.d<old || abs(a.x)>track.barrier(a.d,a.x)-0.949 {fail("position jump on \(scenario)")}
            hit = hit || a.impact>0.25
            let sample=a.sample(0.5)
            for mode in 0..<4 {
                let p=renderer.pose(sample,false,mode,32.0/9.0,Float(race.time))
                let eye=SIMD2(p.eye.x,p.eye.z)
                var clearance=Float.greatestFiniteMagnitude
                for k in -27...3 {
                    let t=track.at(sample.d+Double(k)*0.5)
                    clearance=min(clearance,simd_distance(eye,SIMD2(t.x,t.z)))
                }
                let eyeLimit=track.barrier(sample.d-(mode==3 ? 10.7:mode==0 ? 7.5:0),sample.x)-0.49
                if clearance>Float(eyeLimit) || !clearance.isFinite {fail("camera beyond barrier \(mode) on \(scenario)")}
                if let old=poses[mode] {
                    guard simd_distance(p.eye,old.eye)<0.85,simd_dot(p.forward,old.forward)>0.9995,abs(p.fov-old.fov)<0.15 else {
                        fail("camera discontinuity in \(mode) on \(scenario) at tick \(i), step \(simd_distance(p.eye,old.eye)), angle cosine \(simd_dot(p.forward,old.forward)), FOV delta \(abs(p.fov-old.fov))")
                    }
                }
                poses[mode]=p
            }
            if i==7 {_ = frame(2,2)}
        }
        guard hit else {fail("missing impact on \(scenario)")}
        let epoch=race.generation
        race.reset(2)
        for car in [a,b] {
            let c=car.sample(0.2)
            guard race.generation != epoch,c.d==car.d,c.x==car.x,c.yaw==0,c.impact==0,c.cameraSpeed==0,c.boostBlend==0 else {fail("stale pose after restart")}
        }
        _ = frame(2,2)
        print("Passed \(scenario) impact and restart across four cameras")
    }
}

checkMotion()
checkCrashes()

var solo = [Double]()
for camera in 0..<4 {
    let times = lap(1, camera)
    report("Solo camera \(camera)", times)
    solo += times
}
report("Solo combined", solo)
report("Split camera 0", lap(2, 0))
print("Passed all five laps, 0 GPU failures")
