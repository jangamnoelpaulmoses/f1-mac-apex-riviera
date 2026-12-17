import AVFoundation
import os

// A 48 kHz headphone mix. Each rival owns a voice throughout the race so a
// change in running order doesn't swap engines or flip the apparent position.
private struct RivalTone {
    var pitch = 0.0, left = 0.0, right = 0.0
    var delay = 0.0, cutoff = 0.5
}

// Inline storage keeps the sound callback free from heap traffic. Indices
// correspond to fixed car numbers, regardless of which cars are in earshot.
private struct RivalField {
    var pitch = SIMD32<Double>.zero, left = SIMD32<Double>.zero, right = SIMD32<Double>.zero
    var delay = SIMD32<Double>.zero, cutoff = SIMD32<Double>.zero
    subscript(i: Int) -> RivalTone {
        get {RivalTone(pitch:pitch[i],left:left[i],right:right[i],delay:delay[i],cutoff:cutoff[i])}
        set {
            pitch[i] = newValue.pitch
            left[i] = newValue.left
            right[i] = newValue.right
            delay[i] = newValue.delay
            cutoff[i] = newValue.cutoff
        }
    }
}

private struct AudioSnapshot {
    var active = false
    var rpm = 0.22, gas = 0.0, speed = 0.0, shift = 0.0
    var wind = 0.0, gravel = 0.0, curb = 0.0, slip = 0.0
    var boost = false
    var rivals = RivalField()
    var radio = false, puncture = false
    var cockpit = 0.0, wet = 0.0, rain = 0.0, wall = 0.0
    var crowdLeft = 0.0, crowdRight = 0.0, crowdSwell = 0.0
    var lockup = 0.0, brake = 0.0, wheelspin = 0.0, damage = 0.0
    var beepID = 0, green = false
    var hitID = 0, impact = 0.0
    var shiftID = 0, ventID = 0
}

final class Sound: NSObject, AVSpeechSynthesizerDelegate {
    private let engine = AVAudioEngine()
    private let channel = OSAllocatedUnfairLock(initialState: AudioSnapshot())
    var length: Double
    private var engineer: AVSpeechSynthesizer?
    private var transmission: AVSpeechUtterance?
    private var previousGear = 1, lastGas = 0.0, lastImpact = 0.0
    private var wasActive = false
    private var retryAt = 0.0
    private var bumpDelay = 0.0
    private var previousPlace = 0, swell = 0.0
    private static let terraces: [(Double, Double, Bool)] = [
        (-55,68,false), (88,68,false), (610,57,true), (996,46,false),
        (1435,57,true), (1920,46,true), (2195,57,false)
    ]

    private static let monzaTerraces: [(Double,Double,Bool)] = [
        (-55,69,true), (88,69,true), (532,59,true), (750,47,false),
        (1760,59,false), (3580,47,false), (4805,59,true), (5175,47,false)
    ]

    init(length: Double) {
        self.length = length
        super.init()
        let instrument = MotorSynth()
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        let source = AVAudioSourceNode(format: format) { [channel] _, _, frames, buffers in
            let channels = UnsafeMutableAudioBufferListPointer(buffers)
            guard channels.count >= 2, let l = channels[0].mData, let r = channels[1].mData else {
                return kAudio_ParamError
            }
            // Never wait on the rendering or simulation thread. If the game is
            // writing, the mixer keeps the previous settings for this buffer.
            if let snapshot = channel.withLockIfAvailable({ $0 }) { instrument.settings = snapshot }
            instrument.render(l.assumingMemoryBound(to: Float.self),
                              r.assumingMemoryBound(to: Float.self), Int(frames))
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.prepare()
    }

    deinit { engine.stop() }

    // Use the local speech voice. A yellow flag or an urgent pit call may
    // interrupt routine reports. Never queue stale information behind a call.
    func radio(_ message: String, urgent: Bool = false) {
        if engineer == nil {
            engineer = AVSpeechSynthesizer()
            engineer?.delegate = self
        }
        guard let engineer, urgent || transmission == nil else {return}
        if transmission != nil {stopRadio()}
        let line = AVSpeechUtterance(string: message)
        line.voice = AVSpeechSynthesisVoice(language:"en-GB") ?? AVSpeechSynthesisVoice(language:"en-US")
        line.rate = 0.53
        line.pitchMultiplier = 0.93
        line.volume = 0.88
        transmission = line
        engineer.speak(line)
    }

    func stopRadio() {
        guard transmission != nil else {return}
        transmission = nil
        engineer?.stopSpeaking(at: .immediate)
        channel.withLock { $0.radio = false }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        if transmission === utterance { channel.withLock { $0.radio = true } }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        if transmission === utterance {
            transmission = nil
            channel.withLock { $0.radio = false }
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        speechSynthesizer(synthesizer, didFinish: utterance)
    }

    private func start() {
        guard !engine.isRunning else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now >= retryAt else { return }
        do {
            try engine.start()
        } catch {
            // A disconnected output device shouldn't interrupt a race.
            retryAt = now + 2
        }
    }

    func beep(_ green: Bool) {
        channel.withLock {
            $0.green = green
            $0.beepID &+= 1
        }
        start()
    }

    func update(_ cars: [Car], _ active: Bool, _ dt: Double,
                camera: Int = 0, wetness: Double = 0, solo: Bool = false, rain: Double = 0) {
        guard active, let car = cars.first else {
            stopRadio()
            if wasActive {
                channel.withLock { $0.active = false }
                wasActive = false
            }
            return
        }
        start()
        var rivals = RivalField()
        let yaw = car.yaw + (camera == 1 || camera == 2 ? car.spin : 0)
        let forward = cos(yaw), lateral = sin(yaw)
        for other in cars where !solo && other !== car && other.finish == 0 && other.i < Grid.count {
            var dz = other.d - car.d
            dz -= (dz / length).rounded() * length
            let dx = car.x - other.x
            let dist = sqrt(dx*dx + dz*dz + 2.25)
            if dist >= 104 {continue}
            let listener = (car.v*dz - car.vx*dx)/dist
            let source = (other.v*dz - other.vx*dx)/dist
            let doppler = min(1.36, max(0.73, (343+listener)/(343+source)))
            let rear = max(0,(dx*lateral-dz*forward)/dist)
            let proximity = (1-dist/104)/(1+dist*0.21)
            let pan = max(-0.93, min(0.93, (dx*forward+dz*lateral)/dist))
            let level = 0.24*proximity*(0.55 + 0.45*other.throttle)*(1 - 0.26*other.shift)
            let pitch = other.rpm*(209.0 + Double(other.i%5))*doppler
            // Up to 630 microseconds of interaural delay. Roll off high
            // frequencies behind the listener and at increasing distance.
            rivals[other.i] = RivalTone(pitch:pitch,left:level*sqrt(1-pan),right:level*sqrt(1+pan),
                delay:pan*pitch*(0.00063*2048),cutoff:0.88/(1+dist*0.034+rear*1.9))
        }
        var crowdLeft = 0.0, crowdRight = 0.0
        for (center,halfLength,left) in (length==5793 ? Self.monzaTerraces:Self.terraces) {
            let delta = center - car.d
            let dz = max(0,abs(delta-(delta/length).rounded()*length)-halfLength)
            let dx = (left ? 1.0 : -1.0)*18 - car.x
            let strength = 1/(1 + (dz*dz+dx*dx)*0.0019)
            if left {crowdLeft = max(crowdLeft,strength)} else {crowdRight = max(crowdRight,strength)}
        }
        bumpDelay -= dt
        let bump = car.impact > 0.12 && car.impact > lastImpact+0.055 && bumpDelay <= 0
        if bump { bumpDelay = 0.105 }
        if wasActive && (bump || (car.place < previousPlace && !solo)) { swell = 1 }
        else {swell = max(0,swell - dt*0.74)}
        previousPlace = car.place
        channel.withLock { [rivals,crowdLeft,crowdRight] snapshot in
            snapshot.active = true
            snapshot.rpm = car.rpm
            snapshot.gas = car.throttle
            snapshot.speed = car.v
            snapshot.shift = car.shift
            snapshot.wind = min(1, car.v/88)*(1 - car.draft*0.25)
            snapshot.gravel = abs(car.x) > 8 ? 1 : 0
            snapshot.curb = car.curb
            snapshot.slip = car.slip
            snapshot.boost = car.boosting
            snapshot.rivals = rivals
            snapshot.wall = min(10.8,max(-10.8,car.x))
            snapshot.cockpit = camera == 2 ? 1 : (camera == 1 ? 0.6 : 0)
            snapshot.wet = max(0,min(1,car.wet*0.85+wetness*0.15))
            snapshot.rain = min(1,max(0,rain))
            snapshot.crowdLeft = crowdLeft
            snapshot.crowdRight = crowdRight
            snapshot.crowdSwell = swell
            snapshot.puncture = car.puncture
            snapshot.lockup = car.lockup
            snapshot.wheelspin = car.tractionLoss
            snapshot.damage = car.damage
            snapshot.brake = car.brake
            if wasActive {
                if previousGear != car.gear { snapshot.shiftID &+= 1 }
                if lastGas - car.throttle > 0.12 && car.rpm > 0.65 && lastGas > 0.7 {
                    snapshot.ventID &+= 1
                }
                if bump {
                    snapshot.hitID &+= 1
                    snapshot.impact = car.impact
                }
            }
        }
        previousGear = car.gear
        lastGas = car.throttle
        lastImpact = car.impact
        wasActive = true
    }
}

private struct MotorVoice {
    var phase = 0.0, pitch = 50.0
    var left = 0.0, right = 0.0, delay = 0.0, filterL = 0.0, filterR = 0.0
    var goal = RivalTone()

    @inline(__always) mutating func add(_ table: [Double],
                                       _ l: inout Double, _ r: inout Double) {
        if goal.pitch > 0 { pitch += (goal.pitch - pitch)*0.0012 }
        left += (goal.left-left)*0.0012
        right += (goal.right-right)*0.0012
        delay += (goal.delay-delay)*0.0011
        phase += pitch*(2048.0/48000)
        if phase >= 2048 { phase -= 2048 }
        let cutoff = max(0.08,goal.cutoff)
        filterL += (table[Int(phase+2048-delay*0.5) & 2047]-filterL)*cutoff
        filterR += (table[Int(phase+2048+delay*0.5) & 2047]-filterR)*cutoff
        l += left*filterL
        r += right*filterR
    }
}

// Independent pressure waves for spray, wind and spectator noise on each side.
private struct Ambience {
    var wet = 0.0, rain = 0.0, stands = 0.0, drop = 0.0
    var foam = 0.0, wind = 0.0, high = 0.0, low = 0.0, voice = 0.0
    var roar = 0.0, whistle = 0.0

    @inline(__always) mutating func sample(_ white: Double, _ cheer: Double,
                                           _ targetWet: Double, _ targetRain: Double,
                                           _ speed: Double, _ attenuation: Double) -> Double {
        wet += (targetWet-wet)*0.0008
        rain += (targetRain-rain)*0.0001
        stands += (cheer-stands)*0.00022
        wind += (white-wind)*(0.04+speed*0.06)
        foam += (white-foam)*0.45
        // Two broad vocal bands and a much narrower whistle component.
        low += 0.067*voice
        voice += 0.067*(white-low-0.24*voice)
        high += 0.165*roar
        roar += 0.165*(white-high-0.25*roar)
        whistle += ((white > 0.9996 ? white : 0)-whistle)*0.013
        let crowd = (voice*0.17 + roar*(0.055 + whistle*2.3))*stands
        if white > 1-rain*0.004 {drop = 0.095*(0.55 + speed)}
        drop *= 0.984
        let water = (white-foam)*(0.016*rain + 0.076*speed*wet + drop)
        return (water + crowd + wind*speed*speed*0.16)*attenuation
    }
}

// This object belongs to the source node's render callback. All tables, delay
// lines and filter storage are allocated before the engine starts.
private final class MotorSynth {
    var settings = AudioSnapshot()
    private var voices = [MotorVoice](repeating: MotorVoice(), count: Grid.count)
    private var audible = SIMD32<Int32>.zero
    private let engine: [Double], exhaust: [Double], sine: [Double]
    private let induction: [Double]
    private var intakePosition = 0.0
    private var ring = [Double](repeating: 0, count: 8192), offset = 0
    private var sideL = Ambience(), sideR = Ambience()
    private var cockpit = 0.0, wall = 0.0, muffled = 0.0, carcase = 0.0
    private var puncture = 0.0, thump = 0.0, lift = 0.0
    private var random: UInt32 = 2654435769
    private var master = 0.0, pitch = 46.0, loudness = 0.0, rpm = 0.22
    private var rotor = 0.0, turbo = 0.0, whine = 0.0, kerbPhase = 0.0
    private var wind = 0.0, road = 0.0, grain = 0.0, roughness = 0.0
    private var curb = 0.0, gravel = 0.0, speed = 0.0, whistle = 0.0
    private var skid = 0.0, band = 0.0, low = 0.0, breeze = 0.0
    private var shiftID = 0, hitID = 0, ventID = 0, beepID = 0
    private var clunk = 0.0, bang = 0.0, hiss = 0.0
    private var tonePhase = 0.0, toneHz = 0.0, toneFrames = 0, toneLength = 0

    init() {
        // Twelve crank cycles at 100 Hz from a field recording. Asset loads
        // and endian conversion stay outside the realtime audio callback.
        if let url = Bundle.main.url(forResource:"Motor",withExtension:"pcm"),
           let bytes = try? Data(contentsOf:url), bytes.count == 11520 {
            induction = bytes.withUnsafeBytes { raw in
                (0...5760).map { i in
                    let sample = raw.loadUnaligned(fromByteOffset:(i%5760)*2,as:Int16.self)
                    return Double(Int16(littleEndian:sample))/32768
                }
            }
        } else {induction = []}
        func waveform(_ weights: [Double]) -> [Double] {
            var table = [Double](repeating: 0, count: 2048)
            var peak = 0.01
            for i in table.indices {
                let phase = Double(i) * Double.pi / 1024
                for j in 1..<weights.count {
                    let angle = phase*Double(j) + Double(j*j)*0.29
                    table[i] += weights[j]*sin(angle)
                }
                peak = max(peak, abs(table[i]))
            }
            return table.map { $0 / peak }
        }
        // A four-stroke V6 fires three times per crank revolution. The half-
        // speed bank pulses, intake noise and gearbox tone are mixed separately.
        engine = waveform([0,0.46,0.18,1,0.14,0.10,0.56,0.06,0.08,0.31,0.03,
                           0.05,0.21,0.01,0.03,0.16,0.01,0.01,0.10,0.01,0.01,0.07])
        exhaust = waveform([0,0.26,0.78,0.72,0.27,0.12,0.55,0.05,0.16,0.44,
                            0.06,0.02,0.42,0.04,0.02,0.27,0.08,0.02,0.18])
        sine = (0..<2048).map { sin(Double($0) * Double.pi / 1024) }
    }

    @inline(__always) private func noise() -> Double {
        random = random &* 1664525 &+ 1013904223
        return Double(random) * (1.0 / 2147483648) - 1
    }

    @inline(__always) private func softLimit(_ x: Double) -> Float {
        Float(x / (1 + 0.28*x*x))
    }

    @inline(__always) private func echo(_ samples: Double) -> Double {
        let delay = Int(samples), a = ring[(offset-delay) & 8191]
        return a + (ring[(offset-delay-1) & 8191]-a)*(samples-Double(delay))
    }

    func render(_ left: UnsafeMutablePointer<Float>, _ right: UnsafeMutablePointer<Float>, _ count: Int) {
        let s = settings
        if beepID != s.beepID {
            beepID = s.beepID
            toneHz = s.green ? 1046.5 : 698.46
            toneLength = s.green ? 14880 : 6240
            toneFrames = toneLength
            tonePhase = 0
        }
        if shiftID != s.shiftID { shiftID = s.shiftID; clunk = 1 }
        if hitID != s.hitID { hitID = s.hitID; bang = s.impact }
        if ventID != s.ventID { ventID = s.ventID; hiss = 1 }
        if !s.active && master < 0.0001 && toneFrames == 0 {
            left.update(repeating: 0, count: count)
            right.update(repeating: 0, count: count)
            return
        }
        let amplitude = (0.45+0.55*s.gas)*(1-0.51*s.shift)
        let boost = (s.boost ? 0.023 : 0.005)*s.gas
        let targetGain = s.active ? (s.radio ? 0.34 : 1.0) : 0
        let tyreSlip = max(s.slip, s.wheelspin, s.lockup)
        let cheers = 0.65 + 0.88*s.crowdSwell
        let fansL = (s.crowdLeft + s.crowdRight*0.32)*cheers
        let fansR = (s.crowdRight + s.crowdLeft*0.32)*cheers
        let liftTarget = (1-s.gas)*max(0,s.rpm-0.58)
        var voiceCount = 0
        for j in 0..<Grid.count {
            if s.rivals.pitch[j] > 0 || voices[j].left + voices[j].right > 0.00001 {
                if voices[j].left + voices[j].right < 0.00001 {
                    voices[j].pitch = s.rivals.pitch[j]
                    voices[j].phase = Double(j*331 & 2047)
                }
                voices[j].goal = s.rivals[j]
                audible[voiceCount] = Int32(j)
                voiceCount += 1
            }
        }
        let tau = 2048.0/48000
        for i in 0..<count {
            master += (targetGain-master)*(s.active ? 0.0009 : 0.0022)
            rpm += (s.rpm-rpm)*0.0018
            loudness += (amplitude-loudness)*0.0014
            speed += (s.speed-speed)*0.001
            whistle += (boost-whistle)*0.00033
            curb += (s.curb-curb)*0.0022
            gravel += (s.gravel-gravel)*0.001
            skid += (tyreSlip-skid)*0.00065
            breeze += (s.wind-breeze)*0.0003
            cockpit += (s.cockpit-cockpit)*0.00044
            wall += (s.wall-wall)*0.00086
            puncture += ((s.puncture ? 1 : 0)-puncture)*0.0008
            lift += (liftTarget-lift)*0.001

            let white = noise()
            wind += (white-wind)*(0.047+0.11*breeze)
            road += (white-road)*0.023
            grain += (white-grain)*0.29
            roughness += (white-roughness)*0.004
            pitch = rpm*211*(1 + roughness*(0.055 + 0.16*s.damage))
            rotor += pitch*tau
            turbo += (1100+rpm*930)*tau
            whine += (420+speed*14.8)*tau
            kerbPhase += (16+speed*1.65)*tau
            carcase += (speed/2.23)*tau
            if carcase >= 2048 {carcase -= 2048; thump = puncture}
            thump *= 0.996
            if rotor >= 4096 { rotor -= 4096 }
            if turbo >= 2048 { turbo -= 2048 }
            if whine >= 2048 { whine -= 2048 }
            if kerbPhase >= 2048 { kerbPhase -= 2048 }

            var motor = engine[Int(rotor) & 2047]*(0.14 + 0.16*rpm)
            motor += exhaust[Int(rotor*0.5)]*(0.36-0.09*cockpit) + roughness*0.46
            if !induction.isEmpty {
                let index = Int(intakePosition)
                let a = induction[index], b = induction[index+1]
                let intake = a + (b-a)*(intakePosition-Double(index))
                motor += intake*(0.12+0.045*cockpit)
                intakePosition += pitch*0.01
                if intakePosition>=5760 {intakePosition -= 5760}
            }
            motor = (motor + (grain-wind)*0.14*rpm)*loudness
            motor += (grain-wind)*lift*(0.09 + s.damage*0.22)
            muffled += (motor-muffled)*0.16
            motor += (muffled-motor)*0.47*cockpit
            motor += sine[Int(turbo)]*whistle
            motor += sine[Int(whine)]*breeze*(0.014+cockpit*0.016+s.brake*0.01)
            var l = motor, r = motor
            for j in 0..<voiceCount {
                voices[Int(audible[j])].add(engine,&l,&r)
            }

            // A moving resonant band supplies tyre squeal under lateral load.
            let resonance = 0.127 + 0.00072*speed - 0.023*skid
            low += resonance*band
            band += resonance*(white - low - 0.095*band)
            var effects = (wind-road)*0.49*breeze*breeze + road*0.38*breeze
            effects += (grain*0.46*gravel + 0.17*sine[Int(kerbPhase)]*curb)*breeze
            effects += (0.12-0.05*s.wet)*band*skid + (road*1.49+grain*0.38)*thump
            effects += (road*2.5+grain*0.19)*clunk + (road*4.5+grain*0.65)*bang
            effects += (white-grain)*0.084*hiss
            clunk *= 0.9984; bang *= 0.99951; hiss *= 0.99957

            // Distance to the Armco sets the real round-trip delay. The
            // fractional taps sweep smoothly with the car as it changes line.
            ring[offset] = (l+r)*0.5 + 0.32*effects
            let out = 1 - cockpit*0.32
            let samplesPerMetre = (2*48000.0/343)*(1+0.035*breeze*breeze)
            let echoL = echo((12.0-wall)*samplesPerMetre)*(0.115+0.006*wall)
            let echoR = echo((12.0+wall)*samplesPerMetre)*(0.115-0.006*wall)
            l += effects + (echoL + 0.18*echoR + echo(5620)*fansL*0.08)*out
            r += effects + (echoR + 0.18*echoL + echo(5770)*fansR*0.08)*out
            l += sideL.sample(noise(),fansL,s.wet,s.rain,breeze,out)
            r += sideR.sample(noise(),fansR,s.wet,s.rain,breeze,out)
            offset = (offset+1) & 8191
            var beep = 0.0
            if toneFrames > 0 {
                let fade = min(1, Double(min(toneFrames, toneLength-toneFrames))/245)
                beep = 0.16 * fade * sine[Int(tonePhase)]
                tonePhase += toneHz*tau
                if tonePhase >= 2048 { tonePhase -= 2048 }
                toneFrames -= 1
            }
            left[i] = softLimit(l*master + beep)
            right[i] = softLimit(r*master + beep)
        }
    }
}
