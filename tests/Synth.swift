func testSynth() {
    let s = MotorSynth()
    let count = 256
    var left = [Float](repeating: 0, count: count)
    var right = left
    var sum = 0.0, peak = 0.0, n = 0.0, stereo = 0.0
    for i in 0..<6000 {
        let t = Double(i*count)/48000
        s.settings.active = t < 30
        s.settings.rpm = min(0.99, 0.22 + t*0.135)
        s.settings.speed = min(98,t*12.5)
        s.settings.wind = min(1, t*0.12)
        s.settings.gas = min(1,t*0.45)
        s.settings.curb = t > 23 && t < 26 ? 1 : 0
        s.settings.slip = t > 19 && t < 25 ? 1 : 0
        for j in 1...9 {
            let pan = sin(t*2+Double(j))*0.84
            let level = 0.12/Double(j)
            s.settings.rivals[j] = RivalTone(pitch: 137+Double(j)*9, left:level*(1-pan),
                                             right:level*(1+pan),delay:pan*225,cutoff:0.8)
        }
        s.settings.wall = 10.8*sin(t)
        s.settings.cockpit = t > 19 ? 1 : 0
        s.settings.crowdLeft = 0.8
        s.settings.crowdSwell = t>12 && t<13 ? 1 : 0
        s.settings.puncture = t > 25
        s.settings.rain = t > 17 ? 1 : 0
        s.settings.wet = t > 16 ? 0.92 : 0
        s.settings.damage = t > 19 ? 0.78 : 0
        s.settings.radio = t > 12 && t < 17
        if i == 120 || i == 300 { s.settings.beepID += 1; s.settings.green = i == 300 }
        if i%185 == 0 { s.settings.shiftID += 1 }
        if i == 3650 { s.settings.hitID += 1; s.settings.impact = 1 }
        s.render(&left,&right,count)
        for j in 0..<count {
            let a = Double(left[j]), b = Double(right[j])
            peak = max(peak, abs(a), abs(b))
            sum += a*a+b*b
            n += 2
            stereo += abs(a-b)
            if t > 31 { precondition(a == 0 && b == 0) }
        }
    }
    print("Audio RMS",sqrt(sum/n),"peak",peak,"stereo",stereo/n)
    precondition(peak < 0.97 && peak > 0.2 && sqrt(sum/n) < 0.4 && stereo > 0)

    // Compare identical seeds so a result cannot be due to random drift.
    func power(_ mix: AudioSnapshot) -> (Double, Double) {
        let source = MotorSynth()
        source.settings = mix
        var l = 0.0, r = 0.0
        for i in 0..<150 {
            source.render(&left,&right,count)
            guard i > 30 else {continue}
            for j in 0..<count {
                l += Double(left[j]*left[j])
                r += Double(right[j]*right[j])
            }
        }
        return (l,r)
    }
    var mix = AudioSnapshot()
    mix.active = true
    let clear = power(mix)
    mix.radio = true
    precondition(power(mix).0 < clear.0*0.2, "Engineer must duck engine sound")
    mix.radio = false
    mix.rain = 1
    precondition(power(mix).0 > clear.0, "Missing rain layer")
    mix.rain = 0
    mix.rivals[9] = RivalTone(pitch: 204, left:0.025, right:0.225, delay:222)
    let passing = power(mix)
    precondition(passing.1 > passing.0*1.3, "Right-side pass must favor right ear")
}
