import Foundation

let track = Track()
let race = Race(track: track)
let dt = 1.0 / 120
var results = [String: Double]()
for scenario in ["ai", "analog", "digital", "flat", "noSteer", "idle", "2p", "2pIdle"] {
    let n = scenario == "ai" ? 0 : (scenario.hasPrefix("2p") ? 2 : 1)
    race.reset(n)
    precondition(race.time == 0 && race.cars.allSatisfy { $0.finish == 0 && $0.lap == 1 })
    let idle = scenario.lowercased().contains("idle")
    var inputs = [DriverInput(), DriverInput()]
    for i in 0..<(360 * 120) {
        // Update steering at 7.5 Hz to approximate discrete keyboard taps.
        if i % 16 == 0 {
            for j in 0..<n {
                let r = race.cars[j], v = r.v
                let limit = race.speedLimit(r.d + v*0.12), k = track.bend(r.d + v*0.25)
                let outward = copysign(max(0, abs(k)*v*v-5)*0.17, k)
                let steer = (outward - r.x*0.85 - r.vx*0.2) / (9 + v*0.048)
                let digital = abs(steer) < 0.29 ? 0 : copysign(1, steer)
                inputs[j].gas = idle ? 0 : 1
                inputs[j].steer = scenario == "analog" ? steer : (scenario == "noSteer" || idle ? 0 : digital)
                let braking = !idle && scenario != "flat" && scenario != "noSteer"
                inputs[j].brake = braking && v > limit+2 ? 1 : 0
                inputs[j].boost = v < limit-12
            }
        }
        race.tick(dt, inputs)
        for r in race.cars {
            precondition((r.x+r.v+r.d+r.yaw).isFinite && abs(r.x) <= track.barrier(r.d,r.x)-0.949)
            precondition((1...3).contains(r.lap) && (1...8).contains(r.gear))
            precondition((0...1).contains(r.boost) && (0...1).contains(r.rpm))
        }
        if race.cars.allSatisfy({ $0.finish > 0 || ($0.i < n && idle) }) { break }
    }
    let finishers = race.cars.filter { $0.finish > 0 }
    precondition(finishers.count == race.cars.count - (idle ? n : 0), "Race stalled in \(scenario)")
    precondition(finishers.allSatisfy { $0.bestLap > 0 && $0.lap == 3 && $0.place == $0.pos })
    precondition(finishers.map { $0.pos }.sorted() == Array(1...finishers.count))
    results[scenario] = race.cars[0].finish
    print("Passed \(scenario), \(finishers.count) cars finished")
}
precondition(results["digital"]! < results["noSteer"]!)
testSynth()
