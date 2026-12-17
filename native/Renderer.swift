import AppKit
import MetalKit
import simd

typealias Vec = SIMD3<Float>
private typealias V4 = SIMD4<Float>
private typealias Mat = simd_float4x4
private let identity = matrix_identity_float4x4
private let vertical = Vec(0,1,0)
private struct CarMotion {
    var origin:V4
    var clip: Mat
}
private func translated(_ p: Vec) -> Mat {
    var m = identity
    m.columns.3 = V4(p, 1)
    return m
}
private func rotation(_ angle: Float, _ axis: Vec = vertical) -> Mat {
    Mat(simd_quatf(angle: angle, axis: axis))
}

private struct Batch: Decodable {
    let name, tex: String
    let lod, part, kind, start, count: Int
    let shadow: Bool
    let rough, metal, radius: Float
    let center: Vec
    var cutout: Bool {kind==3 || kind==18 || kind==19 || kind==23 || kind==24 || kind==25}
}
private struct ViewData {
    var clip = identity, light = identity, farLight = identity, previous = identity
    var eye = V4.zero, sunLight = V4.zero, right = V4.zero, up = V4.zero
    var forward = V4.zero, params = V4.zero, lens = V4.zero, viewport = V4.zero
    var temporal = V4.zero
    var weather = V4.zero, pavement = V4.zero, event = V4.zero, climate = V4.zero
}
private struct ObjectData {
    var model: Mat
    var material, animation: V4
    var state = V4.zero
    var strike = V4.zero, aero = V4.zero
}
private struct Wake {
    var model: Mat
    var state: V4
}
private struct Command {
    var batch: Batch
    var object: ObjectData
    var texture: MTLTexture
}
struct Pose {
    var eye: Vec
    var forward: Vec
    var up = vertical
    var fov: Float
    var bias: Float = 0
    var verticalBias: Float = 0
}

final class Renderer {
    let gpu: MTLDevice
    let queue: MTLCommandQueue
    let layer = CAMetalLayer()
    private var track: Track
    var daylight = 0
    var replay: [RenderCar]?
    var replaySeconds:Double?
    var replayFlags:Float?
    var replayWater:[Float]?
    var focusCar=0
    var dayProgress:Double?
    var reaction:Float=0
    var skyClock:Float=0
    private var weather=V4.zero
    private var sun=normalize(Vec(-0.37,0.316,0.927))
    private var lastSun=Vec.zero
    private var waterMap:MTLBuffer!
    private var previousModels=[Mat](repeating:identity,count:Grid.count)
    private var broadcastIndex = -1
    private var focusPoint=V4.zero
    private var flags:Float=0
    // Leave rubber only where a loaded contact patch is sliding. Each segment
    // is attached to the cambered racing surface, independent of the car's
    // body motion. An interrupted replay or restart discards the old tails.
    private struct Streak {
        let start, end: Vec
        let width, amount: Float
        let birth: Double
    }
    private var lines=[Streak]()
    private var previousContact=[Vec?](repeating:nil,count:4*Grid.count)
    private var lastTrace = -10.0
    private func traces(_ cars:[RenderCar],_ seconds:Double) {
        if seconds < lastTrace || seconds-lastTrace>0.25 {
            lines.removeAll(keepingCapacity:true)
            previousContact=[Vec?](repeating:nil,count:4*Grid.count)
        }
        if seconds-lastTrace<1/65.0 && seconds>=lastTrace {return}
        lastTrace=seconds
        for car in cars {
            let heading=car.yaw+car.spin
            let s=sin(heading), c=cos(heading)
            for k in 0..<4 {
                let index=4*car.i+k
                let heat=min(1,max(0,(car.scrub[k]-0.254)*2.1))
                guard heat>0.012, car.v>4, car.wet<0.85 else {
                    previousContact[index]=nil
                    continue
                }
                let front=k%2==0
                let side=(k<2 ? -1.0:1.0)*(front ? 0.81:0.76)
                let wheel=front ? 1.74:-1.66
                let x=car.x+c*side+s*wheel
                let d=car.d+(c*wheel-s*side)/max(0.51,1-track.bend(car.d)*x)
                guard abs(x)<9.64 else {previousContact[index]=nil;continue}
                let y=track.height(d,x)-track.road(d,x)
                let p=track.at(d,x,y+0.022)
                if let a=previousContact[index],simd_distance_squared(p,a)<12.25 {
                    let amount=heat*Float(1-car.wet)*0.58
                    lines.append(Streak(start:a,end:p,width:front ? 0.147:0.187,amount:amount,birth:seconds))
                }
                previousContact[index]=p
            }
        }
        var skip=max(0,lines.count-2600)
        while skip<lines.count && seconds-lines[skip].birth>20 {skip+=1}
        if skip>0 {lines.removeFirst(skip)}
    }
    private func tireMarks(_ seconds:Double,_ eye:Vec)->[Wake] {
        var result=[Wake]()
        for line in lines where simd_distance_squared(eye,line.start)<135*135 {
            let forward=line.end-line.start
            let length=simd_length(forward)
            if length<0.022 {continue}
            let z=forward/length
            let x=cross(vertical,z)*line.width
            let fade=min(1,Float(20-(seconds-line.birth))*0.26)
            let m=Mat(columns:(V4(x,0),V4(vertical,0),V4(z*(0.5*length+0.028),0),V4((line.end+line.start)*0.5,1)))
            result.append(Wake(model:m,state:V4(line.amount*fade,-2,0,0)))
        }
        return result
    }
    // Reconstruct each chip from the recorded contact, never from the current
    // camera or a frame counter. Ballistic flight, hard first bounce, then
    // smaller bounces and sliding friction. Chunks settle on the road profile.
    private func scatter(_ cars:[RenderCar],_ seconds:Double)->[Wake] {
        var result=[Wake]()
        for car in cars {
            guard let event=car.hit, event.energy>4.0 else {continue}
            let t=seconds-event.time
            guard t>=0,t<5.8 else {continue}
            let intensity=min(1,sqrt(event.energy/100))
            let nx=event.normal.x,nz=event.normal.y
            let side=event.x+event.point.x*cos(event.heading)+event.point.y*sin(event.heading)
            let along=event.d+event.point.y*cos(event.heading)-event.point.x*sin(event.heading)
            let speed=event.velocity.x*nx+event.velocity.y*nz
            let count=Int(4+intensity*20)
            for j in 0..<count {
                let phi=Double(j)*2.399963+Double(car.i)+event.time*0.4
                let a=sin(phi),b=cos(phi),q=sin(phi*5.82)
                let boost=(2.9+intensity*5.9)*(0.54+0.44*q)
                let kick=event.kind==1 ? -boost:boost*a
                let share=0.43+0.22*b
                let vx=(event.velocity.x-speed*nx)*share+kick*nx+a*3.24*nz
                let vz=(event.velocity.y-speed*nz)*share+kick*nz-a*3.24*nx
                let travel=(1-exp(-1.41*t))/1.41
                let d=along+vz*travel
                let contact=side+vx*travel
                let wall=track.barrier(d,contact)-0.1
                let x=max(-wall,min(wall,contact))
                let size=(j==0 ? 0.155:0.014+0.052*abs(q))*intensity
                var verticalSpeed=0.41+4.22*abs(a)*intensity
                var y=0.21,time=t
                for _ in 0..<4 {
                    let impact=sqrt(verticalSpeed*verticalSpeed+19.62*y)
                    let duration=(verticalSpeed+impact)/9.81
                    if time<duration {y+=time*(verticalSpeed-4.905*time);break}
                    y=0;verticalSpeed=impact*(0.28+0.08*q);time-=duration
                }
                let surface=track.height(d,x)-track.road(d,x)
                let center=track.at(d,x,surface+max(0,y)+size*0.21+0.015)
                let tumble=rotation(Float(phi+t*7.4*exp(-0.8*t)))
                let roll=rotation(Float((t*27+phi)*min(1,y*12)),normalize(Vec(1,0.24,0.64)))
                let m=translated(center)*tumble*roll
                result.append(Wake(model:m,state:V4(-Float(size),Float(t),Float(q),Float(j%4))))
            }
        }
        return result
    }
    func resetHistory(){
        previous=[nil,nil];lastGeneration=nil;broadcastIndex = -1
        lines.removeAll();lastTrace = -10
    }
    func setTrack(_ t:Track) throws {
        let scene=try JSONDecoder().decode([Batch].self,from:Data(contentsOf:origin.appendingPathComponent(t.prefix+"scene.json")))
        var mesh = [MTLBuffer]()
        for name in ["vertices.bin","indices.bin"] {
            let d=try Data(contentsOf:origin.appendingPathComponent(t.prefix+name),options:.mappedIfSafe)
            guard let b=d.withUnsafeBytes({gpu.makeBuffer(bytes:$0.baseAddress!,length:d.count,options:.storageModeShared)}) else {
                throw CocoaError(.fileReadTooLarge)
            }
            mesh.append(b)
        }
        batches=scene;buffers=mesh;track=t
        farReady=false;capturedEnvironment=false;resetHistory()
    }
    private var buffers = [MTLBuffer]()
    private var textures = [String: MTLTexture]()
    private var batches=[Batch]()
    private let solid, alpha, sky, shadeDepth: MTLRenderPipelineState
    private let aaSolid, aaAlpha, aaSky, lens, indirect, foliageDepth: MTLRenderPipelineState
    private let foliage, aaFoliage, wake, aaWake: MTLRenderPipelineState
    private let samples: Int
    private var multisample, beauty, softLight, puddles, mirrorDepth: MTLTexture?
    private var reflectRoad=false
    private var rearView, rearDepth: MTLTexture?
    // The history belongs to a viewport. Never sample across the split.
    private var history = [[MTLTexture]]()
    private var framePhase=0
    private var lastSelection = -1
    private var previous = [Mat?](repeating:nil,count:2)
    private var lastCamera = -1
    private var farMatrix = identity
    private var farReady = false
    private var probeFace = 0
    private let farShadow, blackMirror: MTLTexture
    private var secondary: MTLTexture
    private var probeIndex = 0
    private let hdr: MTLPixelFormat = .rgba16Float
    var wetness: Float = 0.84
    var motionBlur: Float = 1
    private let readDepth, writeDepth, shadowTest: MTLDepthStencilState
    private var depth: MTLTexture?
    private let shadow, environment, placeholder: MTLTexture
    private var capturedEnvironment = false
    private var spin = [V4](repeating:.zero,count:Grid.count)
    private var lastPlayers = -1
    private var lastDistance = 0.0
    private var lastGeneration: UInt64?
    private let origin = Bundle.main.resourceURL!
    var captureURL: URL?
    var gpuTime = 0.0
    var onPresent: ((Double)->Void)?
    var lastSize = CGSize.zero

    init(_ track: Track) throws {
        self.track = track
        let device = MTLCreateSystemDefaultDevice()!
        gpu = device
        queue = device.makeCommandQueue()!
        let format: MTLPixelFormat = .bgra8Unorm_srgb
        layer.device = device
        layer.pixelFormat = format
        layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        layer.isOpaque = true
        layer.displaySyncEnabled = true
        layer.maximumDrawableCount = 3
        layer.presentsWithTransaction = false
        layer.framebufferOnly = !CommandLine.arguments.contains("--capture")
        let source = try String(contentsOf: origin.appendingPathComponent("Riviera.metal"),encoding:.utf8)
        let lib = try device.makeLibrary(source:source,options:nil)
        func pipeline(_ vertex: String, _ fragment: String?, _ blend: Bool = false, _ aa: Int = 1) throws -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.rasterSampleCount = aa
            d.vertexFunction = lib.makeFunction(name:vertex)!
            d.depthAttachmentPixelFormat = (fragment == "showcase" || fragment == "indirect") ? .invalid : .depth32Float
            if let fragment {
                d.fragmentFunction = lib.makeFunction(name:fragment)!
                let c = d.colorAttachments[0]!
                c.pixelFormat = fragment == "showcase" ? format : fragment == "leafDepth" ? .invalid : .rgba16Float
                if fragment=="showcase" {d.colorAttachments[1].pixelFormat = .rgba16Float}
                c.isBlendingEnabled = blend
                if blend { c.writeMask = [.red,.green,.blue] }
                c.sourceRGBBlendFactor = .sourceAlpha
                c.destinationRGBBlendFactor = .oneMinusSourceAlpha
                c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            return try device.makeRenderPipelineState(descriptor:d)
        }
        solid = try pipeline("geometry","shade")
        alpha = try pipeline("geometry","shade",true)
        sky = try pipeline("skyVertex","skyFragment")
        shadeDepth = try pipeline("castShadow",nil)
        let aa = device.supportsTextureSampleCount(2) ? 2:4
        samples = aa
        aaSolid = try pipeline("geometry","shade",false,aa)
        aaAlpha = try pipeline("geometry","shade",true,aa)
        foliage = try pipeline("geometry","cutoutShade")
        aaFoliage = try pipeline("geometry","cutoutShade",false,aa)
        wake = try pipeline("wakeVertex","wakeFragment",true)
        aaWake = try pipeline("wakeVertex","wakeFragment",true,aa)
        aaSky = try pipeline("skyVertex","skyFragment",false,aa)
        lens = try pipeline("skyVertex","showcase")
        indirect = try pipeline("skyVertex","indirect")
        foliageDepth = try pipeline("leafVertex","leafDepth")
        func test(_ compare: MTLCompareFunction,_ write: Bool) -> MTLDepthStencilState {
            let d = MTLDepthStencilDescriptor()
            d.depthCompareFunction = compare
            d.isDepthWriteEnabled = write
            return device.makeDepthStencilState(descriptor:d)!
        }
        readDepth = test(.greaterEqual,false)
        writeDepth = test(.greater,true)
        shadowTest = test(.less,true)
        let shadowDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.depth32Float,width:2048,height:2048,mipmapped:false)
        shadowDesc.storageMode = .private
        shadowDesc.usage = [.renderTarget,.shaderRead]
        shadow = device.makeTexture(descriptor:shadowDesc)!
        shadowDesc.width = 4096; shadowDesc.height = 4096
        farShadow = device.makeTexture(descriptor:shadowDesc)!
        let empty = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba16Float,width:1,height:1,mipmapped:false)
        blackMirror = device.makeTexture(descriptor:empty)!
        let cube = MTLTextureDescriptor.textureCubeDescriptor(pixelFormat:.rgba16Float,size:256,mipmapped:true)
        cube.storageMode = .private
        cube.usage = [.renderTarget,.shaderRead]
        environment = device.makeTexture(descriptor:cube)!
        secondary = device.makeTexture(descriptor:cube)!
        cube.width = 1;cube.height = 1;cube.mipmapLevelCount = 1
        placeholder = device.makeTexture(descriptor:cube)!
        try setTrack(track)
        let loader = MTKTextureLoader(device:device)
        let files = try FileManager.default.contentsOfDirectory(at:origin,includingPropertiesForKeys:nil)
        for url in files where ["jpg","png"].contains(url.pathExtension) {
            let file = url.lastPathComponent
            let linear = file.hasPrefix("track-") || file == "norm.jpg" || file == "wear.png"
            textures[file] = try loader.newTexture(URL:url,options:[.SRGB: !linear,.generateMipmaps:true,.origin: MTKTextureLoader.Origin.topLeft])
        }
    }

    func pose(_ car: RenderCar,_ showcase: Bool,_ camera: Int,_ aspect: Float,_ t: Float) -> Pose {
        let d = car.d, x = car.x
        if showcase {
            let m = transform(car,true)
            let breath = sin(t * 0.20)
            let wide = min(2.45, max(1.35, aspect))
            let distance: Float = 9.15
            let a: Float = 0.93 + 0.065 * breath
            let position = (m * V4(distance*sin(a),1.45+0.075*breath,distance*cos(a),1)).xyz
            let aim = (m * V4(0,0.54,0.23,1)).xyz
            let fov = 2 * atan(4.88 / (wide * distance)) * 180 / .pi
            return Pose(eye:position, forward:normalize(aim-position), fov:fov, bias:min(0.36,0.81/aspect),verticalBias:-0.125)
        }
        let speed = Float(car.cameraSpeed / 90), advance = track.heading(d,2.6)
        let w = Float(0.017 * car.impact + 0.006 * car.curb)*min(1,speed*3) + speed*speed*0.0009
        let vibration = Vec(w*0.20*cos(t*55),w*sin(t*77),0)
        let origin = track.at(d,x,0)
        let wide = min(1.8, max(0,aspect-1.78))
        let up=track.normal(d)
        let head = Float(car.yaw+car.spin)
        let direction = rotation(head,up).actDirection(advance)
        switch camera {
        case 4:
            // A bank of physically stationary track cameras pan and zoom.
            let pair=Int(floor(d/76)),side:Double=pair%2==0 ? 1:-1
            let tower=Double(pair)*76+54
            let position=track.at(tower,side*10.1,pair%3==1 ? 6.9:3.85)
            let aim=origin + advance*1.1 + up*0.63
            let angle=atan(3.9/max(3,simd_distance(aim,position)))*114.59156
            return Pose(eye:position,forward:normalize(aim-position),fov:max(10,min(63,angle)))
        case 1,2:
            let driver = camera==2
            let neck=driver ? min(0.022,max(-0.022,Float(-car.roll*0.74))):0
            let lean=normalize(cross(up,direction))*neck
            let sightHeight:Float=driver ? 0.923:1.319
            let position=origin + (driver ? 0.192 : -0.18)*direction + up*(sightHeight+Float(car.heave))
            let eye = position + lean + vibration
            let glance = driver ? min(0.169,0.24*speed)*max(0,cos(head)) : 0
            let look = normalize(mixVec(direction,track.heading(d+11,6),glance) - up*(0.145+Float(car.pitch)*0.63))
            return Pose(eye:eye,forward:look,up:normalize(up+cross(direction,up)*Float(car.roll)*0.72),fov:(driver ? 72 : 66) - wide*9 + speed*3)
        default:
            let high = camera==3
            let reach = high ? 10.7:7.06+0.56*Double(speed)
            let height:Float = high ? 4.35:1.79+speed*0.12
            // The boom follows an arc of road instead of extending a tangent
            // through the outside wall. Keep the lens inside the barrier even
            // after a kerb strike or a quick change in lateral velocity.
            var rear = d-reach
            for _ in 0..<2 {
                let behind=track.heading(rear,2.6)
                let arc=atan2(advance.x*behind.z-advance.z*behind.x,dot(advance,behind))
                rear=d-reach-x*Double(arc)
            }
            let arm = high ? 0.10:0.24
            let offset = x - sin(car.yaw)*reach*arm
            let guardRail = track.barrier(rear,offset)-0.87
            let eye = track.at(rear,max(-guardRail,min(guardRail,offset)),Double(height)) + vibration*0.42
            let lead = high ? 13.0:8.6
            let look = track.heading(d+lead*0.4,7.5)
            let aim = origin + look*Float(lead) + vertical*(high ? 0.70:0.20)
            let roll = high ? 0:Float(car.turn)*speed*0.009
            let fov = high ? 55-wide*7+speed*4:47-wide*5.8+speed*5+Float(car.boostBlend)*1.15
            return Pose(eye:eye,forward:normalize(aim-eye),up:mixVec(vertical,up,0.34)+cross(advance,vertical)*roll,fov:fov)
        }
    }
    private func transform(_ car: RenderCar, _ showcase: Bool) -> Mat {
        let d = showcase ? 496.0 : car.d, x = showcase ? 0 : car.x
        let forward = track.heading(d,2.6)
        let up=track.normal(d), side=normalize(cross(up,forward))
        let road=Mat(columns:(V4(side,0),V4(up,0),V4(forward,0),V4(track.at(d,x,0),1)))
        return road * rotation(showcase ? 0:Float(car.yaw+car.spin))
    }
    private func view(_ camera: Pose, _ aspect: Float, _ focus: Vec, _ radius: Float, _ time: Float, _ lights: Int) -> ViewData {
        let f = camera.forward, r = normalize(cross(f,camera.up)), u = cross(r,f)
        let sy = tan(camera.fov * .pi/360), sx = sy*aspect
        func row(_ dir: Vec) -> V4 { V4(dir,-dot(dir,camera.eye)) }
        let z = row(f)
        var v = ViewData()
        v.clip = Mat(rows:[row(r)/sx+z*camera.bias,row(u)/sy+z*camera.verticalBias,V4(0,0,0,0.048),z])
        let lr = normalize(cross(-sun,vertical)), lu = cross(lr,-sun)
        let pixel = 2*radius/Float(shadow.width)
        func plane(_ axis: Vec) -> V4 { V4(axis,-round(dot(axis,focus)/pixel)*pixel)/radius }
        v.light = Mat(rows:[plane(lr),plane(lu),V4(-sun/260,0.5+dot(focus,sun)/260),V4(0,0,0,1)])
        v.farLight = farMatrix
        v.weather=weather
        v.lens.y=wetness // Shared by the rear view and environment probes.
        v.climate=V4(1/Float(track.length),replayWater == nil ? track.drying:0,flags,skyClock)
        v.event=focusPoint
        v.eye = V4(camera.eye,time)
        v.sunLight = V4(sun,Float(lights))
        v.right = V4(r,sx)
        v.up = V4(u,sy)
        v.forward = V4(f,0)
        v.params = V4(camera.bias,camera.verticalBias,radius,capturedEnvironment ? 1:0)
        return v
    }

    // Individual silhouette parameters for the sidepods, engine cover
    // and nose. Base suspension, wheel locations and load axes are shared.
    private static let bodyShapes:[V4]=[
        V4(1.018,0.961,0.93,0), V4(0.957,0.93,0.87,0), V4(0.968,0.948,0.96,0),
        V4(0.952,0.915,0.86,0), V4(1.012,1.046,1.03,0), V4(0.98,0.968,0.89,0),
        V4(1.022,0.983,0.98,0), V4(1.006,1.032,1.05,0), V4(0.97,1.09,0.925,0),
        V4(0.987,1.03,1.07,0), V4(1.023,1.087,1.09,0)
    ]
    private func commands(_ scene: [RenderCar]?,_ players: Int,_ v: ViewData,_ selection: Int, driver: Int = -1) -> [Command] {
        let eye = v.eye.xyz, f = v.forward.xyz
        let forwardLimit = sqrt(1+v.right.w*v.right.w+v.up.w*v.up.w)
        var draws = [Command](), transparent = [Command](), leaves = [Command]()
        draws.reserveCapacity(180)
        func add(_ b: Batch, _ matrix: Mat, _ tex: String,_ led: Float = 1, _ dash: RenderCar? = nil,_ state:V4 = .zero,_ velocity:Float = 0, _ strike:V4 = .zero, _ aero:V4 = .zero) {
            var o = ObjectData(model:matrix,material:V4(Float(b.kind),b.rough,b.metal,tex.isEmpty ? 0:1),animation:V4(led,Float(dash?.gear ?? 0),Float((dash?.v ?? 0)*3.6),Float(dash?.rpm ?? 0)))
            o.state=state; o.strike=strike; o.aero=aero
            if (1...4).contains(b.part) {o.animation.y=velocity}
            let cmd = Command(batch:b,object:o,texture:textures[tex] ?? textures["norm.jpg"]!)
            if b.kind==4 || b.kind==7 {transparent.append(cmd)}
            else if b.cutout {leaves.append(cmd)}
            else {draws.append(cmd)}
        }
        for b in batches where b.lod<0 {
            if b.kind==21 && flags<0.5 {continue}
            if b.name.hasPrefix("Wheel crew") {
                if let scene,players>0 {
                    for car in scene where car.pitTime>0 {
                        var crew = transform(car,false)
                        let withdraw = 1 - min(1,Float(car.pitTime)*2.7)
                        crew.columns.0 *= 1+0.49*withdraw
                        add(b,crew,b.tex,1,nil,V4(0,0,0,2))
                    }
                }
                continue
            }
            let rel = b.center-eye
            let range:Float = b.kind==14 ? 135:b.kind==23 ? 560:1160
            if v.params.z<1900 && b.kind != 16 && (dot(rel,f) < -b.radius-65 || length_squared(rel)>(b.radius+range)*(b.radius+range)) { continue }
            if b.kind==24 || b.kind==25 {
                let distance=length(b.center-focusPoint.xyz)
                let proximity=max(0,1-(distance-b.radius*0.48)/61)
                add(b,identity,b.tex,1,nil,V4(proximity*(0.66+0.34*focusPoint.w),0,0,0))
            } else if b.kind==14 || b.kind==15 {
                let pulse=focusPoint.w*max(0,1-length(b.center-focusPoint.xyz)/110)
                let service:Float=b.name.hasPrefix("Spectator") ? 1:0
                add(b,identity,b.tex,1,nil,V4(pulse,weather.x,flags,service))
            } else { add(b,identity,b.tex) }
        }
        if let scene {
            for car in scene where players>0 || car.i==0 {
                if v.params.w==3 && car.i==driver {continue}
                let matrix = transform(car,players==0)
                let rel = matrix.columns.3.xyz-eye, dist = length(rel)
                if dist>410 || (dot(rel,f)*forwardLimit < dist-8 && dist>58) {continue}
                let lod = dist < 22 ? 0 : dist < 72 ? 1 : 2
                let livery = Grid.index(car.i,selection)
                var shape=Self.bodyShapes[livery/2]
                shape.w=Float(car.activeAero)
                let steer=Float(car.steerAngle)
                let handAngle=max(-1.69,min(1.69,-steer*8.1))
                let lean = rotation(Float(car.roll),Vec(0,0,1))
                let tilt = rotation(Float(car.pitch),Vec(1,0,0))
                let lift=Float(car.heave)+0.062*max(0,1-abs(Float(car.pitTime)-1.18)*0.91)
                let body=matrix*translated(Vec(0,lift,0))*tilt*lean
                var pieces = [body]
                for s: Float in [-1,1] {
                    for front in [true,false] {
                        let k=pieces.count-1
                        let hub=0.36+Float(car.wheelLift[k])
                        // Lift the car and visibly release the old wheel from
                        // its hub during the final part of the service.
                        let remaining=Float(car.pitTime)
                        let removal=max(0,1-abs(remaining-1.18)*1.6)
                        let width:Float=(front ? 0.81:0.76)+0.335*removal
                        let wheel=translated(Vec(s*width,hub+0.046*removal,front ? 1.74 : -1.66))
                        // The inside wheel turns further on the same radius.
                        let ackermann=atan2(sin(steer),cos(steer)-s*0.2382*sin(steer))
                        let turn = rotation((s>0 ? 0:Float.pi)+(front ? ackermann:0))
                        pieces.append(matrix*wheel*turn*rotation(spin[car.i][k]*s,Vec(1,0,0)))
                    }
                }
                pieces.append(matrix)
                let pivot = Vec(0,0.755,0.565)
                pieces.append(body*translated(pivot)*rotation(handAngle,Vec(0,0,1))*translated(-pivot))
                for b in batches where b.lod==lod || b.lod==3 {
                    if car.i==driver && b.name=="helmet" {continue}
                    let bright = car.braking || (v.eye.w+Float(car.i)*0.087).truncatingRemainder(dividingBy:0.5)<0.14
                    let tyre=(1...4).contains(b.part)
                    let isFlat=tyre && (car.flatMask & (1<<(b.part-1))) != 0
                    let deflation:Float=isFlat ? 1:0
                    let state=V4(tyre ? Float(car.compound):Float(car.wingDamage),tyre ? deflation:Float(car.damage),Float(b.part==6 ? car.energy:car.wear),Float(b.part))
                    let intensity:Float=tyre ? car.brakeHeat[b.part-1]:(bright ? 1:0.16)
                    add(b,pieces[b.part],b.tex=="car" ? "car\(livery).png":b.tex,b.part==6 ? handAngle:intensity,b.part==6 ? car:nil,state,tyre ? Float(car.wheelSpeed[b.part-1]):0,car.strike,shape)
                }
            }
        }
        leaves.sort {length_squared($0.batch.center-eye)<length_squared($1.batch.center-eye)}
        return draws+leaves+transparent
    }

    private func renderShadow(_ buffer: MTLCommandBuffer, _ v: ViewData, _ draws: [Command], far: Bool = false) {
        let d = MTLRenderPassDescriptor()
        d.depthAttachment.texture = far ? farShadow:shadow
        d.depthAttachment.loadAction = .clear
        d.depthAttachment.clearDepth = 1
        d.depthAttachment.storeAction = .store
        let e = buffer.makeRenderCommandEncoder(descriptor:d)!
        e.label = "Sun occlusion"
        e.setRenderPipelineState(shadeDepth)
        e.setDepthStencilState(shadowTest)
        e.setVertexBuffer(buffers[0],offset:0,index:0)
        var v = v
        e.setVertexBytes(&v,length:MemoryLayout<ViewData>.stride,index:1)
        e.setDepthBias(0.00001,slopeScale:1.15,clamp:0.00032)
        func near(_ b:Batch)->Bool {
            if far || b.lod>=0 || b.name.hasPrefix("Wheel crew"){return true}
            let p=v.light*V4(b.center,1)
            return max(abs(p.x),abs(p.y))<1+(b.radius+1)/max(1,v.params.z)
        }
        for draw in draws where draw.batch.shadow && near(draw.batch) && !draw.batch.cutout && (!far || draw.batch.lod<0) {
            var obj = draw.object
            e.setVertexBytes(&obj,length:MemoryLayout<ObjectData>.stride,index:2)
            e.drawIndexedPrimitives(type:.triangle,indexCount:draw.batch.count,indexType:.uint32,indexBuffer:buffers[1],indexBufferOffset:draw.batch.start*4)
        }
        e.setRenderPipelineState(foliageDepth)
        for draw in draws where draw.batch.shadow && near(draw.batch) && draw.batch.cutout {
            var obj = draw.object
            e.setVertexBytes(&obj,length:MemoryLayout<ObjectData>.stride,index:2)
            e.setFragmentTexture(draw.texture,index:0)
            e.drawIndexedPrimitives(type:.triangle,indexCount:draw.batch.count,indexType:.uint32,indexBuffer:buffers[1],indexBufferOffset:draw.batch.start*4)
        }
        e.endEncoding()
    }
    private func drawScene(_ buffer: MTLCommandBuffer, _ target: MTLTexture, _ zBuffer: MTLTexture,
                           _ v: ViewData, _ draws: [Command], _ player: Int = 0,_ total: Int = 1,_ face: Int = 0, plumes: [Wake] = [], tracks: [Wake] = []) {
        let d = MTLRenderPassDescriptor()
        let c = d.colorAttachments[0]!
        let aa = zBuffer.sampleCount > 1
        c.texture = aa ? multisample:target
        if aa { c.resolveTexture=target }
        c.slice = face
        c.loadAction = player==0 ? .dontCare:.load
        c.storeAction = aa ? .multisampleResolve : .store
        d.depthAttachment.texture = zBuffer
        d.depthAttachment.loadAction = .clear
        d.depthAttachment.clearDepth = 0
        d.depthAttachment.storeAction = .dontCare
        let e = buffer.makeRenderCommandEncoder(descriptor:d)!
        var v = v
        let w = target.width/total
        e.setViewport(MTLViewport(originX:Double(w*player),originY:0,width:Double(w),height:Double(target.height),znear:0,zfar:1))
        e.setScissorRect(MTLScissorRect(x:w*player,y:0,width:w,height:target.height))
        e.setVertexBuffer(buffers[0],offset:0,index:0)
        e.setVertexBytes(&v,length:MemoryLayout<ViewData>.stride,index:1)
        e.setFragmentBytes(&v,length:MemoryLayout<ViewData>.stride,index:1)
        e.setFragmentBuffer(waterMap,offset:0,index:3)
        e.setFragmentTexture(textures["sky.jpg"],index:1)
        e.setFragmentTexture(textures["midday.jpg"] ?? textures["sky.jpg"],index:10)
        e.setFragmentTexture(textures["overcast.jpg"] ?? textures["sky.jpg"],index:11)
        e.setFragmentTexture(textures["norm.jpg"],index:2)
        e.setFragmentTexture(textures["wear.png"],index:3)
        e.setFragmentTexture(shadow,index:4)
        e.setFragmentTexture(capturedEnvironment ? (probeIndex==0 ? environment:secondary):placeholder,index:5)
        e.setFragmentTexture(v.params.w==1 && reflectRoad ? puddles ?? blackMirror:blackMirror,index:6)
        e.setFragmentTexture(farShadow,index:7)
        e.setFragmentTexture(textures["tarmac.jpg"],index:8)
        e.setFragmentTexture(textures["asphalt_track.jpg"],index:12)
        e.setFragmentTexture(textures["track-nor_gl.jpg"],index:13)
        e.setFragmentTexture(textures["track-Rough.jpg"],index:14)
        e.setFragmentTexture(textures["grass_ground.jpg"],index:15)
        e.setFragmentTexture(textures["gravel_floor_02.jpg"],index:16)
        e.setFragmentTexture(textures["asphalt_pit_lane.jpg"],index:17)
        e.setFragmentTexture(v.params.w==1 && v.forward.w>0 ? rearView:blackMirror,index:9)
        e.setRenderPipelineState(aa ? aaSolid : solid)
        e.setDepthStencilState(writeDepth)
        var transparent = false,cutouts = false
        func backdrop() {
            e.setDepthStencilState(readDepth)
            e.setRenderPipelineState(aa ? aaSky : sky)
            e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        }
        for draw in draws {
            let b = draw.batch
            if v.params.w==2 && (b.kind==2 || b.kind==22 || b.kind==7 || b.kind==12 || b.kind==13 || b.kind==4) {continue}
            if !cutouts && b.cutout {
                e.setRenderPipelineState(aa ? aaFoliage:foliage)
                cutouts=true
            }
            if !transparent && (b.kind==4 || b.kind==7) {
                backdrop()
                e.setRenderPipelineState(aa ? aaAlpha : alpha)
                transparent = true
            }
            var obj = draw.object
            e.setVertexBytes(&obj,length:MemoryLayout<ObjectData>.stride,index:2)
            e.setFragmentBytes(&obj,length:MemoryLayout<ObjectData>.stride,index:2)
            e.setFragmentTexture(draw.texture,index:0)
            e.drawIndexedPrimitives(type:.triangle,indexCount:b.count,indexType:.uint32,indexBuffer:buffers[1],indexBufferOffset:b.start*4)
        }
        if !transparent {backdrop()}
        if !tracks.isEmpty || !plumes.isEmpty {
            e.setRenderPipelineState(aa ? aaWake:wake)
            e.setDepthStencilState(readDepth)
            func instances(_ list:[Wake],_ count:Int) {
                guard !list.isEmpty else {return}
                list.withUnsafeBytes { bytes in
                    if bytes.count<=4096 {
                        e.setVertexBytes(bytes.baseAddress!,length:bytes.count,index:3)
                    } else {
                        let b=gpu.makeBuffer(bytes:bytes.baseAddress!,length:bytes.count,options:.storageModeShared)
                        e.setVertexBuffer(b,offset:0,index:3)
                    }
                }
                e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:6*count,instanceCount:list.count)
            }
            instances(tracks,1);instances(plumes,114)
        }
        e.endEncoding()
    }
    private func newDepth(_ width: Int,_ height: Int,_ sampleCount: Int = 1,_ format: MTLPixelFormat = .depth32Float) -> MTLTexture {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:format,width:width,height:height,mipmapped:false)
        if sampleCount>1 {desc.textureType = .type2DMultisample;desc.sampleCount = sampleCount}
        desc.usage = .renderTarget;desc.storageMode = .memoryless
        if !gpu.supportsFamily(.apple1) {desc.storageMode = .private}
        return gpu.makeTexture(descriptor:desc)!
    }
    private func probe(_ buffer: MTLCommandBuffer,_ point: Vec, refresh: Bool = false) {
        let depth = newDepth(256,256)
        let target = probeIndex==0 ? environment:secondary
        let X=Vec(1,0,0), Y=vertical, Z=Vec(0,0,1)
        capturedEnvironment = false
        for (face,axis) in [X,-X,Y,-Y,Z,-Z].enumerated() {
            if refresh && face != probeFace { continue }
            let up = face==2 ? -Z:face==3 ? Z:Y
            let cam = Pose(eye:point,forward:axis,up:up,fov:90)
            var frame = view(cam,1,point,52,0,0)
            // Cube maps use the opposite horizontal handedness from our road camera.
            frame.clip = Mat(diagonal:V4(-1,1,1,1))*frame.clip
            frame.right = -frame.right * V4(1,1,1,-1)
            let list = commands(nil,1,frame,0)
            if face==0 && !refresh {renderShadow(buffer,frame,list)}
            drawScene(buffer,target,depth,frame,list,0,1,face)
        }
        probeFace = refresh ? (probeFace+1)%6 : 0
        let blit = buffer.makeBlitCommandEncoder()!
        blit.generateMipmaps(for:target)
        blit.endEncoding()
        capturedEnvironment = true
    }

    func render(race: Race, players: Int, camera: Int, selection: Int, time: Double, dt: Double, lights: Int, aa: Bool, fraction: Double = 1) {
        guard let drawable = layer.nextDrawable(),let cb = queue.makeCommandBuffer() else{return}
        let surface = drawable.texture
        encode(surface:surface,cb:cb,race:race,players:players,camera:camera,selection:selection,time:time,dt:dt,lights:lights,aa:aa,fraction:fraction)
        drawable.addPresentedHandler { [weak self] presented in
            let timestamp = presented.presentedTime
            DispatchQueue.main.async { self?.onPresent?(timestamp) }
        }
        cb.addCompletedHandler { [weak self] b in
            let ms = (b.gpuEndTime-b.gpuStartTime)*1000
            if let error = b.error { NSLog("Metal error %@",error.localizedDescription) }
            DispatchQueue.main.async { self?.gpuTime = ms }
        }
        cb.present(drawable)
        cb.commit()
    }
    func encode(surface: MTLTexture, cb: MTLCommandBuffer, race: Race, players: Int, camera: Int, selection: Int, time: Double, dt: Double, lights: Int, aa: Bool, fraction: Double = 1) {
        let cars = replay ?? race.cars.prefix(race.timeTrial ? 1:race.cars.count).map { $0.sample(fraction) }
        let leader=cars[focusCar]
        let seconds=replaySeconds ?? race.time
        let progress=Float(dayProgress ?? min(1,max(0,leader.d/(Double(race.laps)*track.length))))
        let elevation: Float = daylight==1 ? 0.81:daylight==2 ? -0.23:daylight==3 ? 0.55-progress*0.82:0.18
        let azimuth:Float=daylight==1 ? -1.21:daylight==3 ? -1.36+progress*1.14:-0.382
        let dusk = max(0,min(1,(0.075-elevation)*4.7))
        skyClock=Float(seconds)*0.00034
        sun=normalize(Vec(sin(azimuth),max(0.15,elevation+0.1),cos(azimuth)))
        if length_squared(lastSun-sun)>0.00035 {farReady=false; lastSun=sun}
        weather=V4(Float(track.rain),elevation,dusk,Float(camera))
        flags=replayFlags ?? (race.safetyCar>0 ? 2:(race.yellow>0 ? 1:0))
        focusPoint=V4(track.at(leader.d,leader.x),max(reaction,Float(leader.impact)))
        waterMap=(replayWater ?? track.displaced).withUnsafeBytes{gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count,options:.storageModeShared)!}
        let matrices=cars.map{transform($0,players==0)}
        let sampleCount = aa ? samples:1
        let showcase = players==0
        let total = max(1,players)
        let w = surface.width/total, h = surface.height
        let aspect = Float(w)/Float(h)
        func target(_ width: Int,_ height: Int, mips: Bool = false) -> MTLTexture {
            let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:hdr,width:max(1,width),height:max(1,height),mipmapped:mips)
            desc.storageMode = .private
            desc.usage = [.renderTarget,.shaderRead]
            return gpu.makeTexture(descriptor:desc)!
        }
        if depth?.width != w || depth?.height != h || depth?.sampleCount != sampleCount {
            depth = newDepth(w,h,sampleCount)
            multisample = sampleCount==1 ? nil:newDepth(w,h,sampleCount,hdr)
            beauty = target(w,h)
            softLight = target(w/2,h/2,mips:true)
            let div = 5
            puddles = target(w/div,h/div,mips:true)
            mirrorDepth = newDepth(max(1,w/div),max(1,h/div))
            lastSize = CGSize(width:surface.width,height:surface.height)
            previous = [nil,nil]
        }
        if history.count != total || history.first?.first?.width != surface.width || history.first?.first?.height != h {
            history=(0..<total).map {_ in [target(surface.width,h),target(surface.width,h)]}
            previous=[nil,nil]
        }
        if !farReady {
            var wide = ViewData()
            let r = normalize(cross(-sun,vertical)), u = cross(r,-sun)
            let park = track.circuit==3
            let center = park ? Vec(-558,4,347):Vec(153,0,-30)
            let axis: (Vec,Float)->V4 = { a,radius in V4(a,-dot(center,a))/radius }
            farMatrix = Mat(rows:[axis(r,park ? 1470:680),axis(u,park ? 1430:580),axis(-sun,park ? 3450:1800)+V4(0,0,0,0.5),V4(0,0,0,1)])
            wide.light=farMatrix
            wide.eye=V4(center,0)
            wide.params.z=2000
            renderShadow(cb,wide,commands(nil,1,wide,0),far:true)
            farReady=true
        }
        let restarted=lastGeneration != race.generation
        lastGeneration=race.generation
        for car in cars {
            for wheel in 0..<4 {
                let angle=spin[car.i][wheel]+Float(dt*car.wheelSpeed[wheel])
                spin[car.i][wheel] = (showcase || restarted) ? 0 : angle.truncatingRemainder(dividingBy:2 * .pi)
            }
        }
        if restarted {lastTrace = -10;lines.removeAll()}
        if !showcase {traces(cars,seconds)}
        let fragments=showcase ? []:scatter(cars,seconds)
        let cut=camera==4 ? Int(floor(leader.d/76)) : -1
        let jumped = abs(lastDistance-cars[0].d)>50 && cars[0].v==0
        let reset = selection != lastSelection || cut != broadcastIndex || restarted || !capturedEnvironment || players != lastPlayers || lastCamera != camera || jumped
        broadcastIndex=cut
        reflectRoad = aa && wetness>0.08
        for i in 0..<total {
            let car = cars[players==1 ? focusCar:i]
            probeIndex=i
            let eyePos = track.at(showcase ? 496:car.d,showcase ? 0:car.x,1.04)
            if reset { probe(cb,eyePos) }
            else if !showcase && dt>0 && car.v>0.4 {
                // A rolling cube refresh tracks the scenery as it passes each car.
                if total==2 {probeFace=(Int(time*48)%6)}
                probe(cb,eyePos,refresh:true)
            }
            let cam = pose(car,showcase,camera,aspect,Float(time))
            let focus = showcase ? track.at(496) : track.at(car.d+16,car.x)
            var v = view(cam,aspect,focus,showcase ? 10:39,Float(time),lights)
            // Centre an eight-position sequence in pixel space. A static
            // pause keeps a stable projection and never advances history.
            let aaEnabled = dt>0 || showcase
            let valid = !reset && previous[i] != nil && aaEnabled && dt<0.073
            let dx:Float = aaEnabled ? (Float([4,2,6,1,5,3,7,0][framePhase%8])-3.5)*0.115:0
            let dy:Float = aaEnabled ? (Float([2,6,1,4,7,0,3,5][framePhase%8])-3.5)*0.115:0
            let offset=V4(dx*2/Float(w),dy*2/Float(h),0,0)
            for j in 0..<4 {v.clip[j]+=offset*v.clip[j].w}
            v.params.x+=offset.x; v.params.y+=offset.y
            v.temporal=V4(valid ? 1:0,Float(min(Grid.count,cars.count)),0,0)
            v.previous = valid ? previous[i]!:v.clip
            previous[i] = v.clip
            v.viewport = V4(Float(i*w),0,Float(w),Float(h))
            let shutter = !reset && dt>0 && car.v>1 ? min(0.75,Float(0.0032/dt))*motionBlur:0
            v.lens = V4(showcase ? 1:0,wetness,showcase ? 0:shutter,Float(car.v))
            let pavementAt=showcase ? 496:car.d+3
            let normal=track.normal(pavementAt)
            let origin=track.at(pavementAt)
            v.pavement=V4(normal,-dot(normal,origin))
            let list = commands(cars,players,v,selection,driver:camera==2 && !showcase ? car.i:-1)
            renderShadow(cb,v,list)
            if reflectRoad,let puddles,let mirrorDepth {
                var mirror=v
                mirror.params.w=2
                let axis=V4(normal*2,0)
                let reflection=Mat(columns:(axis*normal.x,axis*normal.y,axis*normal.z,axis*v.pavement.w))
                let flip=identity-reflection
                mirror.clip=v.clip*flip
                mirror.eye=V4((flip*V4(cam.eye,1)).xyz,v.eye.w)
                mirror.up=V4(flip.actDirection(v.up.xyz),v.up.w)
                mirror.right=V4(flip.actDirection(v.right.xyz),v.right.w)
                mirror.forward=V4(flip.actDirection(v.forward.xyz),v.forward.w)
                drawScene(cb,puddles,mirrorDepth,mirror,list)
                let m=cb.makeBlitCommandEncoder()!
                m.generateMipmaps(for:puddles);m.endEncoding()
            }
            if !showcase && (camera==1 || camera==2) {
                // Share a rear-facing image between the two angled mirrors.
                if rearView == nil {
                    rearView=target(768,144)
                    rearDepth=newDepth(768,144)
                }
                let heading=rotation(Float(car.yaw+car.spin),track.normal(car.d)).actDirection(track.heading(car.d,2.6))
                let rear = Pose(eye:track.at(car.d,car.x,0.93)-heading*1.74,
                                forward:normalize(-heading-vertical*0.048),fov:23)
                var rv=view(rear,768.0/144.0,focus,39,Float(time),lights)
                rv.params.w=3
                let carsBehind=commands(cars,players,rv,selection,driver:car.i)
                drawScene(cb,rearView!,rearDepth!,rv,carsBehind)
                v.forward.w=1
            }
            guard let beauty,let softLight,let depth else {return}
            var plumes=[Wake]()
            if !showcase {
                for racer in cars where racer.v>12 {
                    let m=transform(racer,false)
                    let rel=m.columns.3.xyz-cam.eye
                    if length_squared(rel)>115*115 || dot(rel,cam.forward)<0 {continue}
                    let speed=Float(racer.v)
                    let spray=max(0,wetness-0.48)*min(1,(speed-12)/42)
                    let bump=Float(racer.curb+racer.impact)
                    let scrape=max(0,(speed-72)/14)
                    let block=max(bump,scrape)
                    let pulse=max(0,sin(Float(racer.d*0.083))+0.48*sin(Float(racer.d*0.19))-0.46)
                    let sparks=min(1,block*pulse)*min(1,speed/50)
                    // Detached spray, dry lock-up smoke and gravel dust use
                    // separate emitters, with a denser plume under wheelspin.
                    let front=max(racer.scrub.x,racer.scrub.z)
                    let rear=max(racer.scrub.y,racer.scrub.w)
                    // A momentary wheelspin in a slow chicane has much less
                    // energy than a locked wheel arriving at racing speed.
                    let slip=max(front,rear)
                    let speedFactor=min(1,max(0,(speed*slip-11)/17))
                    let slide=min(1,max(0,(slip-0.52)*2.2))*speedFactor
                    let loose=track.circuit==3 && abs(racer.x)>9.65 && track.apron(racer.d,racer.x)<0.6
                    if (slide>0.05 || loose) && wetness<1.24 {
                        let strength=loose ? min(1,speed/40):slide
                        let state=V4(speed,-3,strength*max(0,1-wetness*0.78),loose ? 2:front>rear ? 1:0)
                        plumes.append(Wake(model:m,state:state))
                    }
                    if spray>0 || sparks>0 {
                        plumes.append(Wake(model:m,state:V4(speed,spray,sparks,Float(racer.i*89+7))))
                    }
                }
            }
            if dusk>0 && !showcase {
                let count=Int(ceil(track.length/53))
                let index=Int((track.mod(car.d+135))/53)
                for j in (index-4)...(index+5) {
                    let k=(j+count)%count
                    let side:Double=k%2==0 ? 1:-1
                    let d=Double(k)*53-135
                    let point=track.at(d,side*(track.barrier(d,side)-0.41),10.85)
                    let delta=point-cam.eye
                    if dot(delta,cam.forward)>0 && length_squared(delta)<42025 {
                        let scale:Float=0.81+length(delta)*0.013
                        plumes.append(Wake(model:translated(point),state:V4(scale,-1,dusk,0)))
                    }
                }
            }
            plumes+=fragments
            let tracks=showcase ? []:tireMarks(seconds,cam.eye)
            drawScene(cb,beauty,depth,v,list,plumes:plumes,tracks:tracks)
            func post(_ target: MTLTexture,_ state: MTLRenderPipelineState,_ output: Bool) {
                let d = MTLRenderPassDescriptor()
                d.colorAttachments[0].texture = target
                d.colorAttachments[0].loadAction = output && i>0 ? .load : .dontCare
                d.colorAttachments[0].storeAction = .store
                if output {
                    d.colorAttachments[1].texture=history[i][framePhase&1]
                    d.colorAttachments[1].loadAction = .dontCare
                    d.colorAttachments[1].storeAction = .store
                }
                let e = cb.makeRenderCommandEncoder(descriptor:d)!
                if output {
                    e.setViewport(MTLViewport(originX:Double(i*w),originY:0,width:Double(w),height:Double(h),znear:0,zfar:1))
                    e.setScissorRect(MTLScissorRect(x:i*w,y:0,width:w,height:h))
                }
                var viewData = v
                e.setVertexBytes(&viewData,length:MemoryLayout<ViewData>.stride,index:1)
                e.setFragmentBytes(&viewData,length:MemoryLayout<ViewData>.stride,index:1)
                e.setFragmentTexture(beauty,index:0)
                if output {
                    e.setFragmentTexture(softLight,index:1)
                    e.setFragmentTexture(history[i][1-(framePhase&1)],index:2)
                    var velocities=[CarMotion]()
                    for (k,matrix) in matrices.enumerated(){
                        let old=reset ? matrix:previousModels[k]
                        velocities.append(CarMotion(origin:matrix.columns.3,clip:v.previous*old*matrix.inverse))
                    }
                    while velocities.count<Grid.count {velocities.append(CarMotion(origin:V4(repeating:1e5),clip:v.previous))}
                    velocities.withUnsafeBytes { bytes in
                        e.setFragmentBytes(bytes.baseAddress!,length:bytes.count,index:2)
                    }
                }
                e.setRenderPipelineState(state)
                e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
                e.endEncoding()
            }
            post(softLight,indirect,false)
            let m=cb.makeBlitCommandEncoder()!
            m.generateMipmaps(for:softLight);m.endEncoding()
            post(surface,lens,true)
        }
        for (k,matrix) in matrices.enumerated(){previousModels[k]=matrix}
        framePhase=(framePhase+1)%8;lastSelection=selection
        lastCamera=camera
        lastPlayers=players
        lastDistance=cars[0].d
        if let path = captureURL {
            captureURL = nil
            saveFrame(cb,surface,path)
        }
    }
    private func saveFrame(_ cb: MTLCommandBuffer,_ texture: MTLTexture,_ dest: URL) {
        let w=texture.width,h=texture.height,stride=w*4
        let staging=gpu.makeBuffer(length:stride*h,options:.storageModeShared)!
        let e=cb.makeBlitCommandEncoder()!
        e.copy(from:texture,sourceSlice:0,sourceLevel:0,sourceOrigin:MTLOrigin(x:0,y:0,z:0),
               sourceSize:MTLSize(width:w,height:h,depth:1),to:staging,destinationOffset:0,
               destinationBytesPerRow:stride,destinationBytesPerImage:stride*h)
        e.endEncoding()
        cb.addCompletedHandler { _ in
            let data=Data(bytes:staging.contents(),count:stride*h)
            let provider=CGDataProvider(data:data as CFData)!
            let info=CGBitmapInfo.byteOrder32Little.union(CGBitmapInfo(rawValue:CGImageAlphaInfo.noneSkipFirst.rawValue))
            let image=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:stride,
                              space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:info,provider:provider,
                              decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
            let bitmap=NSBitmapImageRep(cgImage:image)
            try? bitmap.representation(using:.png,properties:[:])?.write(to:dest)
        }
    }
}
private extension SIMD4 where Scalar==Float {
    var xyz: Vec { Vec(x,y,z) }
}
private extension simd_float4x4 {
    func actDirection(_ v: Vec) -> Vec { (self*V4(v,0)).xyz }
}
private func mixVec(_ a: Vec,_ b: Vec,_ t: Float)->Vec{a*(1-t)+b*t}
