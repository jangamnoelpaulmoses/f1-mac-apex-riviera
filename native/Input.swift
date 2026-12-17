import AppKit
import GameController
import CoreHaptics
import ForceFeedback
import IOKit.hid

/// AppKit forwards physical key codes, including the two Shift keys separately.
/// Poll analog controls at the simulation rate; deliver discrete UI presses once.
final class GameInput {
    var response=0
    private var digitalWheel=[0.0,0.0]
    // Map the centre more gently without giving up either steering stop.
    static func curve(_ raw:Double,_ response:Int,_ speed:Double)->Double {
        let t=min(1,max(0,(speed-14)/57))
        let gain=response==0 ? 0.53+0.16*t:response==1 ? 0.29+0.10*t:0
        return raw*(1-gain*(1-raw*raw))
    }
    // Keyboard and D-pad use a time-based rack. Rapid countersteer
    // passes through centre faster than the initial application of lock.
    static func ramp(_ previous:Double,_ target:Double,_ response:Int,_ speed:Double,_ dt:Double)->Double {
        if response==2 {return target}
        let t=min(1,max(0,(speed-14)/57))
        let rise=response==0 ? 5.1-2.45*t:7.3-2.8*t
        if target*previous<0 {
            // Only use the faster return rate up to centre. Spending even a
            // partial frame at that rate on the far side makes reversals
            // depend on the display's refresh rate.
            let untilCentre=abs(previous)/13.4
            if dt>=untilCentre {return target*min(1,(dt-untilCentre)*rise)}
            return previous+target*13.4*dt
        }
        let slew=target==0 ? 12.8:rise
        return previous+min(dt*slew,max(-dt*slew,target-previous))
    }

    var onCommand: ((String) -> Void)?

    private let lock = NSLock()
    private var keys = Set<UInt16>()
    private var controllers: [GCController?] = [nil, nil]
    private var haptics: [PadFeedback?] = [nil, nil]
    private var wheels: [GCRacingWheel] = []
    private var damper: SteeringDamper?
    private var wheelDriven = false
    private var lastPlayers = 1, lastFeedback = 0.0
    private var didDrive = [false, false]
    private var observers: [NSObjectProtocol] = []

    init() {
        // Automated runs must not acquire an attached wheel or change the
        // player's controller assignments.
        guard !CommandLine.arguments.contains("--bench"),
              !CommandLine.arguments.contains("--capture") else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] note in
            if let controller = note.object as? GCController { self?.attach(controller) }
        })
        observers.append(center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] note in
            if let controller = note.object as? GCController { self?.detach(controller) }
        })
        GCController.controllers().forEach(attach)
        for event in [Notification.Name.GCRacingWheelDidConnect, .GCRacingWheelDidDisconnect,
                      NSApplication.didBecomeActiveNotification] {
            observers.append(center.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
                self?.acquireWheels()
            })
        }
        for event in [NSApplication.willResignActiveNotification, NSApplication.willTerminateNotification] {
            observers.append(center.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
                self?.clear()
                self?.releaseWheels()
            })
        }
        acquireWheels()
    }

    deinit {
        clear()
        releaseWheels()
        for token in observers { NotificationCenter.default.removeObserver(token) }
    }

    func key(_ code: UInt16, _ down: Bool) {
        lock.lock()
        if down { keys.insert(code) } else { keys.remove(code) }
        lock.unlock()
    }

    func clear() {
        lock.lock()
        keys.removeAll(keepingCapacity: true)
        digitalWheel = [0,0]
        lock.unlock()
        stopFeedback()
        didDrive = [false, false]
        wheelDriven = false
    }

    // The wheel is exclusive while acquired. Drop it on focus loss so
    // switching to another simulator does not leave the pedals locked.
    private func releaseWheels() {
        wheelDriven = false
        damper = nil
        for wheel in wheels where wheel.isAcquired { wheel.relinquishDevice() }
        wheels.removeAll()
    }

    private func acquireWheels() {
        guard NSApp?.isActive == true else { return }
        let connected = GCRacingWheel.connectedRacingWheels
        damper = nil
        wheelDriven = false
        wheels.removeAll { !connected.contains($0) || !$0.isAcquired }
        for wheel in connected where wheels.count < 2 && !wheels.contains(wheel) {
            do { try wheel.acquireDevice() } catch { continue }
            wheels.append(wheel)
            let buttons = wheel.wheelInput.buttons
            let bindings: [(GCButtonElementName, String)] = [
                (.x, "pit"), (.y, "camera"), (.menu, "pause"), (.a, "select"), (.b, "back")
            ]
            for (button, action) in bindings {
                buttons[button]?.pressedInput.pressedDidChangeHandler = { [weak self, weak wheel] _, _, pressed in
                    guard pressed, let self, let wheel, let i = self.wheels.firstIndex(of: wheel) else {return}
                    self.onCommand?(action == "pit" && i == 1 && self.lastPlayers == 2 ? "pit2" : action)
                }
            }
        }
        if connected.count == 1, let name = wheels.first?.vendorName {
            damper = SteeringDamper(product: name)
        }
    }

    // In split screen a single wheel gets the first seat, leaving a single
    // gamepad usable by the other player. Preserve existing pad slots otherwise.
    private func driver(for slot: Int, players: Int) -> Int {
        if players == 1 { return slot == 0 || controllers[0] == nil ? 0 : -1 }
        if wheels.count == 1, controllers[1-slot] == nil { return 1 }
        return slot
    }

    private func bind(_ button: GCControllerButtonInput, _ command: String) {
        button.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            DispatchQueue.main.async { [weak self] in self?.onCommand?(command) }
        }
    }

    private func attach(_ controller: GCController) {
        guard let pad = controller.extendedGamepad else { return }
        lock.lock()
        guard !controllers.contains(where: { $0 === controller }),
              let slot = controllers.firstIndex(where: { $0 == nil }) else {
            lock.unlock()
            return
        }
        controllers[slot] = controller
        lock.unlock()
        haptics[slot] = PadFeedback(controller)
        controller.playerIndex = slot == 0 ? .index1 : .index2
        bind(pad.buttonMenu, "pause")
        bind(pad.buttonY, "camera")
        bind(pad.buttonA, "select")
        pad.buttonX.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed, let self else { return }
            let player = self.driver(for: slot, players: self.lastPlayers)
            if player >= 0 { self.onCommand?(player == 1 ? "pit2" : "pit") }
        }
        bind(pad.buttonB, "back")
        bind(pad.dpad.up, "up")
        bind(pad.dpad.down, "down")
        bind(pad.dpad.left, "left")
        bind(pad.dpad.right, "right")

        // Require the stick to return toward centre between menu selections.
        var armed = true
        pad.leftThumbstick.valueChangedHandler = { [weak self] _, x, y in
            let magnitude = max(abs(x), abs(y))
            if magnitude < 0.38 { armed = true }
            guard armed && magnitude > 0.64 else { return }
            armed = false
            let command = abs(x) > abs(y) ? (x < 0 ? "left" : "right") : (y < 0 ? "down" : "up")
            DispatchQueue.main.async { [weak self] in self?.onCommand?(command) }
        }
    }

    private func detach(_ controller: GCController) {
        // Keep the remaining pad in its player slot, even if P1 disconnected.
        lock.lock()
        if let slot = controllers.firstIndex(where: { $0 === controller }) {
            controllers[slot] = nil
            haptics[slot]?.stop()
            haptics[slot] = nil
            didDrive[slot] = false
        }
        lock.unlock()
        for other in GCController.controllers() where other !== controller { attach(other) }
    }

    private func axis(_ raw: Float, deadZone: Double) -> Double {
        let magnitude = max(0, min(1, (abs(Double(raw)) - deadZone) / (1 - deadZone)))
        return raw < 0 ? -magnitude : magnitude
    }

    func read(players: Int, elapsed: Double=1.0/120, speeds: SIMD2<Double> = .zero) -> [DriverInput] {
        lastPlayers = players
        lock.lock()
        let held = keys, pads = controllers
        lock.unlock()
        return (0..<min(2, max(0, players))).map { i in
            let wasd = i == 0
            let arrows = i == 1 || players == 1
            func down(_ primary: UInt16, _ secondary: UInt16) -> Bool {
                (wasd && held.contains(primary)) || (arrows && held.contains(secondary))
            }
            var input = DriverInput()
            input.gas = down(13, 126) ? 1 : 0
            input.brake = down(1, 125) ? 1 : 0
            let left = down(0, 123), right = down(2, 124)
            var digitalDemand:Double = (left ? 1 : 0) - (right ? 1 : 0)
            input.boost = down(56, 60)
            if let slot = pads.indices.first(where: { pads[$0] != nil && self.driver(for: $0, players: players) == i }),
               let pad = pads[slot]?.extendedGamepad {
                let gas = axis(pad.rightTrigger.value, deadZone: 0.035)
                let brake = axis(pad.leftTrigger.value, deadZone: 0.035)
                input.gas = max(input.gas, gas)
                input.brake = max(input.brake, brake)
                if gas > 0 || brake > 0 { didDrive[slot] = true }
                if !left && !right {
                    let digital = pad.dpad.xAxis.value
                    if abs(digital)>0.5 {digitalDemand=digital>0 ? -1:1}
                    else {input.steer=Self.curve(-axis(pad.leftThumbstick.xAxis.value,deadZone:0.10),response,speeds[i])}
                }
                input.boost = input.boost || pad.buttonA.isPressed || pad.rightShoulder.isPressed
            }
            digitalWheel[i]=Self.ramp(digitalWheel[i],digitalDemand,response,speeds[i],min(0.08,max(0,elapsed)))
            if abs(digitalWheel[i])>abs(input.steer) {input.steer=digitalWheel[i]}
            if wheels.indices.contains(i) {
                let profile = wheels[i].wheelInput
                let gas = profile.acceleratorPedal?.pressedInput.value ?? 0
                let brake = profile.brakePedal?.pressedInput.value ?? 0
                if i == 0 && max(gas,brake) > 0.03 {wheelDriven = true}
                input.gas = max(input.gas, axis(gas, deadZone: 0.015))
                input.brake = max(input.brake, axis(brake, deadZone: 0.015))
                let wheel = profile.wheel
                // A formula car reaches full lock at about half a turn.
                let scale = max(1, min(3, wheel.maximumDegreesOfRotation / 360))
                let raw = (wheel.absoluteInput?.value ?? 0) * scale
                let angle = -axis(raw, deadZone: 0.008)
                let calibrated=0.48*angle+0.52*Self.curve(angle,response,speeds[i])
                if abs(calibrated)>abs(input.steer) {input.steer=calibrated}
                input.boost = input.boost || profile.buttons[.rightPaddle]?.pressedInput.isPressed == true
            }
            return input
        }
    }

    private func stopFeedback() {
        if lastFeedback == 0 {return}
        lastFeedback = 0
        for pad in haptics { pad?.stop() }
        damper?.stop()
    }

    func feedback(_ cars: [Car], players: Int, active: Bool) {
        guard active, players > 0, NSApp?.isActive == true else {stopFeedback(); return}
        guard (damper != nil && wheelDriven) || didDrive[0] || didDrive[1] else {return}
        let now = ProcessInfo.processInfo.systemUptime
        guard now-lastFeedback >= 1.0/36 else {return}
        lastFeedback = now
        for slot in controllers.indices where didDrive[slot] {
            let i = driver(for: slot, players: players)
            if cars.indices.contains(i), cars[i].finish == 0 {
                haptics[slot]?.update(cars[i], now)
            } else { haptics[slot]?.stop() }
        }
        if let damper, wheelDriven, let car = cars.first {
            if car.finish == 0 {damper.update(car,now)} else {damper.stop()}
        }
    }
}

// Keep the haptic path independent of the sound switch. Motor commands are
// rate limited and short-lived, even if a controller goes out of range.
private final class PadFeedback {
    private weak var pad: GCDualSenseGamepad?
    private let engine: CHHapticEngine?
    private var player: CHHapticPatternPlayer?
    private var starting = false, nextStart = 0.0, nextPulse = 0.0
    private var strength: Float = 0, brakes = -1, power = -1, gear = 0

    init(_ controller: GCController) {
        pad = controller.extendedGamepad as? GCDualSenseGamepad
        engine = controller.haptics?.createEngine(withLocality: .default)
        engine?.playsHapticsOnly = true
        engine?.isAutoShutdownEnabled = true
        engine?.resetHandler = { [weak self] in
            DispatchQueue.main.async { self?.player = nil }
        }
        engine?.stoppedHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.player = nil }
        }
    }

    private func prepare(_ now: Double) {
        guard let engine, !starting, now >= nextStart else {return}
        starting = true
        nextStart = now + 1.5
        engine.start { [weak self] error in
            DispatchQueue.main.async {
                guard let self else {return}
                self.starting = false
                if error != nil {return}
                let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.85),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.4)
                ], relativeTime: 0, duration: 0.28)
                guard let pattern = try? CHHapticPattern(events: [event], parameters: []) else {return}
                self.player = try? self.engine?.makePlayer(with: pattern)
                self.nextPulse = 0
            }
        }
    }

    func stop() {
        if brakes >= 0 {pad?.leftTrigger.setModeOff()}
        if power >= 0 {pad?.rightTrigger.setModeOff()}
        brakes = -1
        power = -1
        gear = 0
        quiet()
    }

    private func quiet() {
        if nextPulse > 0 {try? player?.stop(atTime: CHHapticTimeImmediate)}
        strength = 0
        nextPulse = 0
    }

    func update(_ car: Car, _ now: Double) {
        let speed = min(1, car.v/42)
        let traction = min(1, max(car.tractionLoss, car.lockup))
        if let pad {
            // The brake firms up under load, then releases on lockup. The
            // accelerator goes light when a rear tyre starts to spin.
            let b = Int(2 + 4*speed*(1 - car.lockup))
            let p = Int(1 + 2*speed*(1 - car.tractionLoss))
            if b != brakes {
                pad.leftTrigger.setModeSlopeFeedback(startPosition: 0.08, endPosition: 0.93,
                                                      startStrength: 0.06, endStrength: Float(b)*0.083)
                brakes = b
            }
            if p != power {
                pad.rightTrigger.setModeFeedbackWithStartPosition(0.12, resistiveStrength: Float(p)*0.071)
                power = p
            }
        }

        let bump = car.impact*0.8
        let rumble = speed*car.curb*(0.24 + 0.10*sin(car.d*4.4))
        let skid = speed*car.slip*0.18 + traction*0.24
        let shift = gear != 0 && gear != car.gear ? 0.27 : 0
        gear = car.gear
        let requested = min(0.86, rumble + skid + max(bump, shift))
        if requested < 0.025 {quiet(); return}
        guard let player else {prepare(now);return}
        let value = Float(requested)
        if abs(strength-value)<0.012 && now<nextPulse {return}
        let sharp = Float(min(0.54, rumble + skid + shift) - bump*0.43)
        do {
            let gain = CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: value, relativeTime: 0)
            let timbre = CHHapticDynamicParameter(parameterID: .hapticSharpnessControl, value: sharp, relativeTime: 0)
            if now >= nextPulse {
                try player.start(atTime: CHHapticTimeImmediate)
                nextPulse = now + 0.25
            }
            try player.sendParameters([gain,timbre],atTime: CHHapticTimeImmediate)
            strength = value
        } catch {self.player = nil; quiet()}
    }
}

// The Game Controller wheel API exposes input only. Some USB wheels additionally
// publish a ForceFeedback driver. Use its native velocity damper, never a direct
// torque command. Only a unique matching wheel with one actuated axis qualifies.
private final class SteeringDamper {
    private let device: FFDeviceObjectReference
    private var effect: FFEffectObjectReference?
    private var renew = 0.0
    private static let damperID = CFUUIDCreateFromString(nil, "E559C468-C5CD-11D6-8A1C-00039353BD00" as CFString)

    init?(product: String) {
        guard !product.isEmpty, let matches = IOServiceMatching(kIOHIDDeviceKey) else {return nil}
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault,matches,&iterator) == KERN_SUCCESS else {return nil}
        defer {IOObjectRelease(iterator)}
        var selected: io_service_t = 0
        defer {if selected != 0 {IOObjectRelease(selected)}}
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer {IOObjectRelease(service)}
            guard let name = IORegistryEntryCreateCFProperty(service,kIOHIDProductKey as CFString,nil,0)?.takeRetainedValue() as? String,
                  product.caseInsensitiveCompare(name) == .orderedSame, FFIsForceFeedback(service) == 0 else {continue}
            guard selected == 0 else {return nil}
            IOObjectRetain(service)
            selected = service
        }
        var ref: FFDeviceObjectReference?
        guard selected != 0, FFCreateDevice(selected,&ref) == 0, let ref else {return nil}
        device = ref
        var caps = FFCAPABILITIES()
        guard FFDeviceGetForceFeedbackCapabilities(ref,&caps) == 0, caps.numFfAxes == 1,
              caps.ffAxes.0 == FFJOFS_X,
              caps.supportedEffects & UInt32(FFCAP_ET_DAMPER) != 0 else {return nil}

        var axis: UInt32 = UInt32(FFJOFS_X), direction: Int32 = 0
        var resistance = FFCONDITION(lOffset: 0, lPositiveCoefficient: 6000, lNegativeCoefficient: 6000,
                                     dwPositiveSaturation: 6000, dwNegativeSaturation: 6000, lDeadBand: 0)
        let result = withUnsafeMutablePointer(to: &axis) { a in
            withUnsafeMutablePointer(to: &direction) { d in
                withUnsafeMutablePointer(to: &resistance) { r in
                    var definition = FFEFFECT()
                    definition.dwSize = UInt32(MemoryLayout<FFEFFECT>.size)
                    definition.dwFlags = UInt32(FFEFF_OBJECTOFFSETS) | UInt32(FFEFF_CARTESIAN)
                    definition.dwDuration = 230_000
                    definition.dwGain = 0
                    definition.dwTriggerButton = UInt32(FFEB_NOTRIGGER)
                    definition.cAxes = 1
                    definition.rgdwAxes = a
                    definition.rglDirection = d
                    definition.cbTypeSpecificParams = UInt32(MemoryLayout<FFCONDITION>.size)
                    definition.lpvTypeSpecificParams = UnsafeMutableRawPointer(r)
                    return FFDeviceCreateEffect(ref,Self.damperID,&definition,&effect)
                }
            }
        }
        if result < 0 || effect == nil {return nil}
    }

    deinit {
        stop()
        if let effect {FFDeviceReleaseEffect(device,effect)}
        FFReleaseDevice(device)
    }

    func stop() {
        if renew != 0, let effect {FFEffectStop(effect)}
        renew = 0
    }

    func update(_ car: Car, _ now: Double) {
        guard car.v > 1 else {stop();return}
        guard let effect, now>=renew else {return}
        let grip = 1 - min(0.78, max(car.lockup, car.slip)*0.68 + car.wet*0.1)
        let load = min(1,car.v/65)*(0.65+0.35*abs(car.turn))
        var definition = FFEFFECT()
        definition.dwSize = UInt32(MemoryLayout<FFEFFECT>.size)
        definition.dwGain = UInt32(min(1800, max(0, (500 + load*1200)*grip + car.curb*220)))
        let result = FFEffectSetParameters(effect,&definition,UInt32(FFEP_GAIN | FFEP_START))
        renew = now + (result < 0 ? 2 : 0.12)
    }
}
