import Foundation

/// Local weather runs on the simulation clock, including in link races.
/// Rain replaces the water displaced by cars. The track stores the removed
/// depth relative to an increasing baseline, avoiding per-tick grid sweeps.
struct Conditions {
    var rain=0.0
    var water=0.0
    var cycle=0.0
    mutating func reset(_ type:Int, _ race:Race) {
        rain=type==2 ? 0.82:0
        water=[0.0,0.39,0.92,0.16][type]
        cycle=0
        apply(race)
    }
    private func apply(_ race:Race){
        race.wetness=water
        race.track.rain=rain
    }
    mutating func tick(_ type:Int,_ race:Race) {
        if type==3 {
            // A front crosses the circuit, then clears. Standing water takes
            // longer to disperse than rain in the air.
            let span=Double(race.laps)*race.track.length/50
            let p=race.time/span
            func ramp(_ lo:Double,_ hi:Double)->Double {
                let t=min(1,max(0,(p-lo)/(hi-lo)))
                return t*t*(3-2*t)
            }
            cycle=p
            rain=ramp(0.05,0.28)*(1-ramp(0.41,0.62))
            let perSecond=rain*0.075-(1-rain)*0.021
            water=min(1,max(0.02,water+perSecond/120))
            apply(race)
        }
        race.track.drying += Float(rain)*0.0045/120
    }
    var film:Float { Float(min(1.62,water*1.68+(water>0 ? 0.06:0))) }
}

struct ReplaySample {
    var cars:[RenderCar]
    let time:Double
    let weather:Conditions
    let reaction:Float
    let flags:Float
    let water:[Float]
}

/// Keep the last twelve minutes at 30 samples/s. The renderer interpolates
/// on the presentation clock. Replays never mutate the finished race.
final class ReplayBuffer {
    private var samples=[ReplaySample]()
    private var first=0
    private let capacity=30*60*12
    private var stride=0
    private var water=[Float]()
    var duration:Double {Double(max(0,samples.count-1))/30}
    func clear(){
        samples.removeAll(keepingCapacity:true)
        first=0;stride=0;water=[]
    }
    func record(_ race:Race,_ weather:Conditions,_ reaction:Float) {
        defer {stride=(stride+1)%4}
        guard stride==0 else {return}
        let cars=race.cars.prefix(race.timeTrial ? 1:race.cars.count).map(RenderCar.init)
        // One map per second, shared by the thirty surrounding poses.
        if water.isEmpty || Int(race.time) != Int(max(0,race.time-1.0/30)) {
            water=race.track.displaced.map{max(0,$0-race.track.drying)}
        }
        let s=ReplaySample(cars:cars,time:race.time,weather:weather,reaction:reaction,flags:race.safetyCar>0 ? 2:race.yellow>0 ? 1:0,water:water)
        if samples.count<capacity {samples.append(s)}
        else {samples[first]=s;first=(first+1)%capacity}
    }
    func position(_ clock:Double)->ReplaySample? {
        guard !samples.isEmpty else {return nil}
        let u=max(0,min(duration,clock))*30, i=min(samples.count-1,Int(u))
        let a=samples[(first+i)%capacity],b=samples[(first+min(i+1,samples.count-1))%capacity]
        let t=u-Double(i)
        if t<0.000001 {return a}
        let poses=zip(a.cars,b.cars).map {from,to in from.interpolating(from:to,fraction:1-t)}
        return ReplaySample(cars:poses,time:a.time+(b.time-a.time)*t,weather:a.weather,reaction:a.reaction,flags:a.flags,water:a.water)
    }
}

/// Estimate the flying laps of the rest of the grid on this layout.
/// Each car uses the circuit's braking profile and the current water depth.
func qualify(_ race:Race,lap:Double)->Int {
    let n=Int(race.track.length),ds=race.track.length/Double(n)
    let target=(0..<n).reduce(0.0){$0+ds/max(8,race.speedLimit(Double($1)*ds))}
    // More of the Monza lap is spent at terminal speed. Its measured
    // rolling laps are about 1.18 times the integrated speed profile,
    // versus 1.25 on the coastal layouts. Centre the field accordingly.
    let monza=race.track.circuit==3
    let pole=monza ? 1.14+0.012*race.wetness:1.18+0.038*race.wetness
    let spacing=monza ? 0.010:0.016
    let rivals=race.cars.count-1
    let step=spacing*8/Double(max(1,rivals-1))
    return 1+(0..<rivals).filter{lap>target*(pole+Double($0)*step)}.count
}
