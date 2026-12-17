import Foundation
import simd

func check(_ ok: Bool, _ why: @autoclosure () -> String) {
    guard ok else {
        FileHandle.standardError.write(Data("FAILED \(why())\n".utf8))
        exit(1)
    }
}

let t=Track(3)
let n=6000, ds=t.length/Double(n)
check(t.length==5793 && t.prefix=="c3-","length or course id")
check(simd_length(t.at(0))<0.001 && t.dir(0).z>0.999,"grid and orientation")
check(t.apron(-70,-1)==1 && t.apron(626,1)==1 && t.apron(4100,-1)==0,"paved runoff")
check(t.kerb(0,-1)==0 && t.kerb(618,-1)>0.96 && t.kerb(660,1)>0.96,"kerb placement")
check(t.gravel(2200,1)>0.96 && t.barrier(2200,1)>26 && t.barrier(2200,-1)<16,"Lesmo trap side")
check(t.height(618,-8.32)-t.road(618,-8.32)>0.055 && abs(t.height(-50,-8.32))<0.005,
      "kerb rise at the apex or pit apron")
let turns:[(Double,Double)]=[(624,-1),(661,1),(1105,-1),(1837,1),(1876,-1),(2220,-1),
    (2566,-1),(3643,1),(3733,-1),(3832,1),(4845,-1)]
for (d,s) in turns {
    check(t.bend(d)*s>0.002,"turn missing at \(d) m")
}
check(t.dir(640).x < -0.96,"first chicane lost its transverse leg")
check(t.road(3320,0)<t.road(3000,0)-4 && t.road(3320,0)<t.road(3650,0)-3,
      "no depression under the historic banking")
var length=0.0, low=100.0, high = -100.0, angle=0.0, tight=0.0, span=0.0
var centres=[SIMD2<Float>](), normals=[SIMD2<Float>]()
for i in 0..<n {
    let d=Double(i)*ds
    let p=t.at(d), q=t.at(d+ds), f=t.dir(d), k=t.bend(d)
    centres.append(SIMD2(p.x,p.z))
    let normal=simd_normalize(SIMD2(f.z,-f.x))
    normals.append(normal)
    let chord=simd_length(SIMD2(q.x-p.x,q.z-p.z))
    check(abs(Double(chord)-ds)<0.0004,"sample spacing at \(d)")
    check(simd_distance(p,t.at(d-2*t.length))<0.001,"negative wrap at \(d)")
    check(simd_distance(f,t.dir(d+t.length))<0.0001,"heading wrap at \(d)")
    check(abs(t.grade(d))<0.045 && abs(t.bank(d))<0.045,"slope at \(d)")
    check(abs(k-t.bend(d-ds))<0.008,"curvature jump at \(d)")
    check(abs(simd_dot(f,t.normal(d)))<0.006,"road normal at \(d)")
    length+=Double(chord)
    angle+=k*ds
    tight=max(tight,abs(k))
    low=min(low,Double(p.y))
    high=max(high,Double(p.y))
    for s in [-1.0,1.0] {
        let w=t.barrier(d,s), r=t.gravel(d,s), c=t.kerb(d,s)
        check((11.7...32).contains(w) && (0...1).contains(r) && (0...1).contains(c),"verge at \(d)")
        check(abs(w-t.barrier(d+ds,s))<0.45,"abrupt wall at \(d)")
        // Check the extended verge strip outside the wall too. A reversed
        // segment indicates the inner radius has folded onto itself.
        let a=t.at(d,s*(w+3)), b=t.at(d+ds,s*(t.barrier(d+ds,s)+3))
        let along=simd_dot(b-a,f)
        check(along>0.05,"reversed verge at \(d), side \(s)")
        span=max(span,w)
    }
}
check(abs(length-t.length)<0.04 && abs(angle+2 * .pi)<0.025,"loop length or winding")
check(abs(high-low-12.8)<0.01 && span>29 && (0.04...0.051).contains(tight),"relief, runoff or turn radius")
print(String(format:"Passed %d samples, %.2f m plan length, %.2f m relief, %.2f m maximum barrier offset",n,length,high-low,span))

// Test the static world with the same 11-float vertex format as the renderer.
// Dynamic cars and pit mechanics live in local coordinates. The road, paint
// and verge are themselves the driving surface. Use a spatial hash to find
// the nearest centre point, then project onto its local transverse vector.
struct Batch: Decodable {
    let name:String
    let kind:Int, lod:Int, start:Int, count:Int
}
func resource(_ file:String) throws -> Data {
    try Data(contentsOf: Bundle.main.resourceURL!.appendingPathComponent("c3-"+file),options:.mappedIfSafe)
}
let batches=try JSONDecoder().decode([Batch].self,from:resource("scene.json"))
let vertices=try resource("vertices.bin")
let indices=try resource("indices.bin")
// Recover longitudinal distance and signed lateral offset from the packed
// mesh UVs. A stale vertex buffer can otherwise pass every centreline check.
var visited=Array(repeating:false,count:vertices.count/44)
var contacts=0
vertices.withUnsafeBytes { vr in
    indices.withUnsafeBytes { ir in
        let v=vr.bindMemory(to:Float.self), idx=ir.bindMemory(to:UInt32.self)
        for b in batches where b.lod<0 && (b.kind==2 || b.kind==22) {
            for j in b.start..<(b.start+b.count) {
                let id=Int(idx[j])
                if visited[id] {continue}
                visited[id]=true
                let k=11*id, x=Double(v[k+6]), d=1-Double(v[k+7])
                let p=t.at(d,x)
                let err=simd_length(SIMD2(p.x-v[k],p.z-v[k+2]))
                // Quantisation of the sampled tangent grows with offset.
                let tolerance:Float=abs(x)<=9.7 ? 0.001:0.0025
                check(err<tolerance,"mesh position at \(d), offset \(x)")
                if b.kind==22 {
                    let response=SIMD3(Float(t.kerb(d,x)),Float(t.gravel(d,x)),Float(t.apron(d,x)))
                    let baked=SIMD3(v[k+8],v[k+9],v[k+10])
                    check(simd_distance(response,baked)<0.0002,"material weights at \(d), offset \(x)")
                }
                if abs(x)<=9.7 {
                    // Small-scale chassis excitation is deliberately absent
                    // from the render mesh. The tolerance is five millimetres.
                    check(abs(t.height(d,x)-Double(v[k+1]))<0.005,"wheel surface at \(d), offset \(x)")
                    contacts+=1
                }
            }
        }
    }
}
check(contacts>100000,"insufficient track coverage")
print("Passed \(contacts) rendered road and tyre contact height comparisons")
let cells:Float=32
func cell(_ p:SIMD2<Float>)->Int {
    Int(floor(p.x/cells))*1024+Int(floor(p.y/cells))
}
var grid=[Int:[Int]]()
for (i,p) in centres.enumerated(){grid[cell(p),default:[]].append(i)}
var tested=0, obstacles=0
vertices.withUnsafeBytes { vr in
    indices.withUnsafeBytes { ir in
        let v=vr.bindMemory(to:Float.self), idx=ir.bindMemory(to:UInt32.self)
        for b in batches where b.lod<0 && ![2,12,13,22].contains(b.kind) && !b.name.hasPrefix("Wheel crew") {
            var hits=0, worst=0.0, location=0.0
            for j in b.start..<(b.start+b.count) {
                let id=Int(idx[j])
                if visited[id] {continue}
                visited[id]=true
                let k=id*11,y=v[k+1],p=SIMD2(v[k],v[k+2])
                check((p.x+y+p.y).isFinite,"non-finite vertex in \(b.name)")
                if y < -4 || y>15 {continue}
                tested+=1
                var nearest = -1, dist=cells*cells
                let bucket=cell(p)
                for row in -1...1 {
                    for col in -1...1 {
                        guard let list=grid[bucket+row*1024+col] else {continue}
                        for i in list {
                            let dd=simd_distance_squared(centres[i],p)
                            if dd<dist {dist=dd;nearest=i}
                        }
                    }
                }
                guard nearest>=0 else {continue}
                let dif=p-centres[nearest], left=normals[nearest]
                let d=Double(nearest)*ds+Double(simd_dot(dif,SIMD2(-left.y,left.x)))
                let x=Double(simd_dot(dif,left)), h=Double(y)-t.road(d,x)
                let gap=t.barrier(d,x)-abs(x)
                if h > -0.16 && h < 4 && gap>0.6 {
                    if gap>worst {worst=gap;location=d}
                    hits+=1
                }
            }
            if hits>0 {
                print(String(format:"%@ %d vertices intrude up to %.2f m near %.1f m",b.name,hits,worst,location))
                obstacles+=hits
            }
        }
    }
}
check(tested>10000 && obstacles==0,"\(obstacles) static vertices inside the drivable corridor")
print("Passed \(tested) static scene vertex clearance checks")
