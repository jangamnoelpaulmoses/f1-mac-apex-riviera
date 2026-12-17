import Foundation
import simd

/// Closed racing line in world metres. The binary samples and the road mesh are
/// baked from the same curve. Positive lateral offsets point to the driver's left.
final class Track {
    let length: Double
    let circuit: Int
    var prefix: String { circuit == 0 ? "" : "c\(circuit)-" }
    private let relief: [SIMD2<Double>]
    // Two sides per field. Monza's runoff and kerbs in metres and coverage
    // factors come from the same samples as its wall geometry.
    private let verge: [Float]
    // A strip of 1 m cells per track sector. The fragment shader samples
    // these exact cells too so a drying line actually gains grip.
    static let bins = 512, lanes = 24
    var displaced = [Float](repeating: 0, count: Track.bins*Track.lanes)
    var drying: Float = 0
    var rain: Double = 0
    func clearWater() {
        displaced = [Float](repeating:0,count:Self.bins*Self.lanes)
        drying=0
    }
    func displace(_ d: Double, _ x: Double, _ speed: Double, _ dt: Double) {
        if speed<2 {return}
        let k=Int(mod(d)*Double(Self.bins)/length)%Self.bins
        // Interpolate the tyre footprint between adjacent cell centres.
        // Rounding it to one cell shifted the whole drying strip by a
        // metre on small steering corrections across a lane boundary.
        let lane=min(Double(Self.lanes-2),max(1,x+Double(Self.lanes)/2-0.5))
        let left=min(Self.lanes-3,Int(lane))
        let t=Float(lane-Double(left))
        let mid=k*Self.lanes+left
        let amount=Float(min(speed,85)*dt*0.008)
        let footprint=SIMD4<Float>(1-t,0.63+0.37*t,1-0.37*t,t)
        for i in 0..<4 where footprint[i]>0 {
            let j=mid-1+i
            displaced[j]=min(0.78+drying,max(displaced[j],drying)+amount*footprint[i])
        }
    }
    @inline(__always) func water(_ d: Double,_ x: Double,_ wet: Double)->Double {
        if wet<0.001 {return 0}
        // Match the lateral interpolation used by the road shader. Each
        // tyre can cross the drying line without a step in available grip.
        let lane=min(Double(Self.lanes-1),max(0,x+Double(Self.lanes)/2-0.5))
        let left=min(Self.lanes-2,Int(lane))
        let j=Int(mod(d)*Double(Self.bins)/length)%Self.bins*Self.lanes+left
        let removed=Double(max(0,displaced[j]+Float(lane-Double(left))*(displaced[j+1]-displaced[j])-drying))
        let pool = max(0,sin(d*0.137+x*0.38)+cos(d*0.051-x*0.64)-1.1)
        return min(1,wet*max(0.12,0.84 + 0.36*pool + 0.016*abs(x)-removed))
    }
    private let points: [SIMD2<Double>]
    private let tangent: [SIMD2<Double>]
    private let curvature: [Double]
    private let samplesPerMetre: Double

    init(_ circuit: Int = 0) {
        self.circuit=circuit
        let prefix=circuit==0 ? "" : "c\(circuit)-"
        var elevations = [SIMD2<Double>](repeating:.zero,count:6000)
        var distance = 2978.9438154815534
        if let file = Bundle.main.resourceURL?.appendingPathComponent(prefix+"profile.bin"),
           let data=try? Data(contentsOf:file),data.count==6001*8 {
            data.withUnsafeBytes { raw in
                distance = raw.loadUnaligned(as:Double.self)
                for i in 0..<6000 {
                    elevations[i]=SIMD2<Double>(raw.loadUnaligned(fromByteOffset:8+i*8,as:SIMD2<Float>.self))
                }
            }
        }
        if circuit==3 {
            guard let file=Bundle.main.resourceURL?.appendingPathComponent(prefix+"verge.bin"),
                  let data=try? Data(contentsOf:file),data.count==6000*6*4 else {
                fatalError("The Monza circuit requires 6,000 verge samples.")
            }
            verge=data.withUnsafeBytes { raw in
                (0..<6000*6).map{raw.loadUnaligned(fromByteOffset:$0*4,as:Float.self)}
            }
        } else {
            verge=[]
        }
        length=distance
        relief=elevations
        guard let url = Bundle.main.resourceURL?.appendingPathComponent(prefix+"track.bin"),
              let data = try? Data(contentsOf: url), data.count == 6000 * 8 else {
            fatalError("The app requires a track.bin containing 6,000 pairs of 32-bit coordinates.")
        }
        let count = data.count / 8
        let scale = Double(count) / length
        let samples = data.withUnsafeBytes { raw in
            (0..<count).map { index in
                SIMD2<Double>(raw.loadUnaligned(fromByteOffset: index * 8, as: SIMD2<Float>.self))
            }
        }
        let tangents = (0..<count).map { index in
            simd_normalize(samples[(index + 1) % count] - samples[(index + count - 1) % count])
        }
        // Signed heading change across twelve samples, centred at each point.
        curvature = (0..<count).map { index in
            let a = tangents[(index + count - 6) % count]
            let b = tangents[(index + 6) % count]
            return (a.y * b.x - a.x * b.y) * (scale / 12)
        }
        points = samples
        tangent = tangents
        samplesPerMetre = scale
    }

    @inline(__always)
    func mod(_ d: Double) -> Double {
        let remainder = d.truncatingRemainder(dividingBy: length)
        if remainder >= 0 { return remainder }
        let wrapped = remainder + length
        return wrapped == length ? 0 : wrapped
    }

    @inline(__always)
    private func interval(_ d: Double) -> (Int, Int, Double) {
        let position = mod(d) * samplesPerMetre
        let i = min(Int(position), points.count - 1)
        return (i, i + 1 == points.count ? 0 : i + 1, position - Double(i))
    }

    @inline(__always)
    private func forward(_ i: Int, _ j: Int, _ t: Double) -> SIMD2<Double> {
        simd_normalize(tangent[i] + (tangent[j] - tangent[i]) * t)
    }

    func bend(_ d: Double) -> Double {
        let (i, j, t) = interval(d)
        return curvature[i] + (curvature[j] - curvature[i]) * t
    }

    func dir(_ d: Double) -> SIMD3<Float> {
        let (i, j, t) = interval(d)
        let f = forward(i, j, t)
        return simd_normalize(SIMD3(Float(f.x), Float(grade(d)), Float(f.y)))
    }

    @inline(__always) private func edge(_ d: Double, _ side: Double, _ field: Int, _ fallback: Double) -> Double {
        if verge.isEmpty {return fallback}
        let (i,j,t)=interval(d)
        let k=field+(side<0 ? 1:0)
        let a=Double(verge[i*6+k]), b=Double(verge[j*6+k])
        return a+(b-a)*t
    }
    @inline(__always) func barrier(_ d:Double,_ side:Double)->Double {edge(d,side,0,11.72)}
    @inline(__always) func kerb(_ d:Double,_ side:Double)->Double {edge(d,side,2,1)}
    @inline(__always) func gravel(_ d:Double,_ side:Double)->Double {edge(d,side,4,0)}
    // Paved escape route and pit apron. The shader interpolates these same
    // smooth ramps on the verge geometry in buildTrack.
    @inline(__always) func apron(_ d:Double,_ side:Double)->Double {
        if circuit != 3 {return 0}
        let u=mod(d)
        let a=side<0 ? 170.0 : 103.0, b=side<0 ? 232.0 : 140.0
        let pit=(min(u,length-u)-a)/(b-a)
        let chicane=(abs(u-626)-32)/24
        let k=max(0,min(1,min(pit,chicane)))
        return 1-k*k*(3-2*k)
    }

    @inline(__always) private func surface(_ d:Double) -> SIMD2<Double> {
        let (i,j,t)=interval(d)
        return relief[i]+(relief[j]-relief[i])*t
    }
    @inline(__always) func bank(_ d:Double) -> Double {surface(d).y}
    @inline(__always) func grade(_ d:Double) -> Double {(surface(d+2).x-surface(d-2).x)*0.25}
    @inline(__always) func road(_ d:Double,_ x:Double) -> Double {
        let p=surface(d)
        return p.x+p.y*(circuit==3 ? max(-13,min(13,x)):x)
    }
    func height(_ d:Double,_ x:Double) -> Double {
        let edge=abs(x)
        let small=sin(d*1.69+x*0.34)*0.002 + cos(d*0.54-x)*0.0026
        if circuit==3 {
            let asphalt=road(d,x)+small
            if edge>9.7 {
                let runoff=min(1,(edge-9.7)*2)*(1-apron(d,x))
                let vibration=sin(d*3.61+x*2.41)+cos(d*2.86-x*4.9)+sin(d*5.53+x*3.66)
                return asphalt+runoff*(0.005+0.006*gravel(d,x))*vibration
            }
            if edge<=7.15 || edge>=8.48 {return asphalt}
            let rise:Double
            if edge<7.30 {rise=(edge-7.15)*0.011/0.15}
            else if edge<7.94 {rise=0.011+(edge-7.30)*0.038/0.64}
            else if edge<8.32 {rise=0.049+(edge-7.94)*0.015/0.38}
            else {rise=0.064*(8.48-edge)/0.16}
            return asphalt+rise*kerb(d,x)
        }
        let rumble=min(max(0,(edge-7.13)*0.061),0.064)*min(1,max(0,(8.49-edge)*7.7))
        return road(d,x)+rumble*(1+0.105*sin(d/length*7489.56))+small
    }
    func normal(_ d:Double)->SIMD3<Float>{
        let f = heading(d,3.2)
        var side=simd_normalize(simd_cross(SIMD3<Float>(0,1,0),f))
        side.y=Float(bank(d))
        return simd_normalize(simd_cross(f,side))
    }
    // Symmetric tangents suppress abrupt changes at spline joins without
    // delaying steering or drifting away from the sampled track.
    func heading(_ d: Double,_ span: Double) -> SIMD3<Float> {
        let middle = dir(d)*6
        let near = (dir(d-span*0.5)+dir(d+span*0.5))*4
        return simd_normalize(middle+near+dir(d-span)+dir(d+span))
    }

    func at(_ d: Double, _ x: Double = 0, _ y: Double = 0) -> SIMD3<Float> {
        let (i, j, t) = interval(d)
        var p = points[i] + (points[j] - points[i]) * t
        if x != 0 {
            let f = forward(i, j, t)
            p += SIMD2(f.y, -f.x) * x
        }
        return SIMD3(Float(p.x), Float(y+road(d,x)), Float(p.y))
    }
}
