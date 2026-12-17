import AppKit
import QuartzCore
import GameController

private func ink(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    let component = { (shift: Int) in CGFloat((hex >> shift) & 255) / 255 }
    return CGColor(srgbRed: component(16), green: component(8), blue: component(0), alpha: alpha)
}

private let night = ink(0x090c12, 0.92), deep = ink(0x090c12)
private let ivory = ink(0xf8f9f4), silver = ink(0xc4c9d3), graphite = ink(0x242a35, 0.91)
private let lime = ink(0xd4ff34), cyan = ink(0x5ce7ff), red = ink(0xff423d)
private let amber = ink(0xffb33d), darkSegment = ink(0x404751), keycap = ink(0x414954)

private func stroke(_ path: CGPath, in parent: CALayer, fill: CGColor? = nil,
                    edge: CGColor? = nil, width: CGFloat = 0) -> CAShapeLayer {
    let layer = CAShapeLayer()
    layer.frame = parent.bounds
    layer.path = path
    layer.fillColor = fill
    layer.strokeColor = edge
    layer.lineWidth = width
    layer.lineJoin = .round
    layer.lineCap = .round
    parent.addSublayer(layer)
    return layer
}

@discardableResult
private func plate(_ parent: CALayer, _ color: CGColor, _ x: CGFloat, _ y: CGFloat,
                   _ width: CGFloat, _ height: CGFloat, _ slope: CGFloat = 0) -> CAShapeLayer {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: x+slope, y: y))
    path.addLine(to: CGPoint(x: x+width+slope, y: y))
    path.addLine(to: CGPoint(x: x+width, y: y+height))
    path.addLine(to: CGPoint(x: x, y: y+height))
    path.closeSubpath()
    return stroke(path, in: parent, fill: color)
}

private extension CATextLayer {
    func show(_ value: String) {
        if string as? String != value { string = value }
    }
}

/// Broadcast instruments for a single viewport. All layout dimensions are relative
/// to a 1080-point racing view. Keep timing and speed inside the driver's eyeline
/// even when the horizontal field of view spans an entire dual-UHD display.
final class RaceHUD: CALayer {
    private var track: Track!
    private var index = 0
    private var accent: CGColor { index == 0 ? lime : cyan }
    private let content = CALayer()
    private let standings = CALayer(), timer = CALayer(), instruments = CALayer()
    private let startRack = CALayer(), status = CALayer(), warning = CALayer(), map = CALayer()
    private let raceControl = CALayer()
    private let classification = CALayer()
    private struct IntervalRow {
        let base, stripe: CAShapeLayer
        let rank, number, name, tyre, gap: CATextLayer
    }
    private var intervals=[IntervalRow]()
    private var nextInterval=0.0
    private var lastGeneration:UInt64?
    private var energyMode=CATextLayer(), aeroMode=CATextLayer()
    private var energyPlate=CAShapeLayer(), aeroPlate=CAShapeLayer()
    private var selectedCar = -1
    private let teamColors=Grid.entries.map{ ink($0.color) }
    private var flagPlate = CAShapeLayer(), tyreRing = CAShapeLayer()
    private var flag = CATextLayer(), session = CATextLayer(), moisture = CATextLayer()
    private var positionKey = CATextLayer(), timedSession = CATextLayer()
    private var tyre = CATextLayer(), temperature = CATextLayer(), wear = CATextLayer()
    private var fuel = CATextLayer(), damage = CATextLayer()
    private var positionLabel = CATextLayer(), totalCars = CATextLayer(), lap = CATextLayer(), totalLaps = CATextLayer()
    private var clock = CATextLayer(), record = CATextLayer(), speedText = CATextLayer(), gear = CATextLayer()
    private var boost = CATextLayer(), hint = CATextLayer(), statusText = CATextLayer()
    private let boostBar = CALayer()
    private var boostPlate = CAShapeLayer()
    private var tach = [CAShapeLayer](), lamps = [CAShapeLayer](), dots = [CAShapeLayer]()
    private var mapScale: CGFloat = 1, mapOrigin = CGPoint.zero
    private var lastRPM = -1, lit = -1
    private var nextRefresh = 0.0, lastClock = -1.0, lastCountdown = -1.0
    private var nextPadCheck = 0.0, padConnected = false
    private var brakingCue = false
    private var labels = [CATextLayer]()

    init(track: Track, index: Int) {
        super.init()
        self.track = track
        self.index = index
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        content.anchorPoint = .zero
        addSublayer(content)
        buildClassification()
        buildIntervals()
        buildTiming()
        buildDashboard()
        buildTelemetry()
        buildMap()
        buildSignals()
        CATransaction.commit()
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) { nil }

    private func group(_ layer: CALayer, _ width: CGFloat, _ height: CGFloat) {
        layer.anchorPoint = .zero
        layer.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        content.addSublayer(layer)
    }

    private enum Face { case label, number, digits }

    @discardableResult
    private func text(_ parent: CALayer, _ value: String, _ size: CGFloat, _ x: CGFloat,
                      _ cy: CGFloat, _ width: CGFloat, _ color: CGColor = ivory,
                      _ face: Face = .label, _ align: CATextLayerAlignmentMode = .left) -> CATextLayer {
        let font: NSFont
        switch face {
        case .label:
            font = NSFont(name: "Barlow-Bold", size: size) ?? .boldSystemFont(ofSize: size)
        case .number:
            font = NSFont(name: "BarlowCondensed-ExtraBoldItalic", size: size) ?? .boldSystemFont(ofSize: size)
        case .digits:
            font = .monospacedDigitSystemFont(ofSize: size, weight: .semibold)
        }
        let label = CATextLayer()
        label.string = value
        label.font = font
        label.fontSize = size
        label.foregroundColor = color
        label.alignmentMode = align
        label.frame = CGRect(x: x, y: cy - font.ascender + 0.5 * font.capHeight,
                             width: width, height: font.ascender - font.descender + 4)
        labels.append(label)
        parent.addSublayer(label)
        return label
    }

    override func layoutSublayers() {
        super.layoutSublayers()
        guard track != nil, bounds.width > 0, bounds.height > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let unit = min(bounds.height / 1080, bounds.width / 1130)
        let width = min(2430, bounds.width / unit)
        let height = bounds.height / unit
        content.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        content.position = CGPoint(x: (bounds.width - width * unit) * 0.5, y: 0)
        content.setAffineTransform(CGAffineTransform(scaleX: unit, y: unit))
        let scale = max(contentsScale, superlayer?.contentsScale ?? 1)
        let density = max(1, (unit * scale * 2).rounded(.up) / 2)
        for label in labels { label.contentsScale = density }
        let edge: CGFloat = 48
        standings.position = CGPoint(x: edge, y: 41)
        classification.position = CGPoint(x: edge, y: 181)
        timer.position = CGPoint(x: width - edge - timer.bounds.width, y: 41)
        instruments.position = CGPoint(x: width - edge - instruments.bounds.width, y: height - edge - instruments.bounds.height)
        map.position = CGPoint(x: edge, y: height - edge - map.bounds.height)
        startRack.position = CGPoint(x: (width - startRack.bounds.width) / 2, y: 135)
        raceControl.position = CGPoint(x:(width-raceControl.bounds.width)/2,y:54)
        status.position = CGPoint(x: (width - status.bounds.width) / 2, y: 135)
        warning.position = CGPoint(x: (width - warning.bounds.width) / 2, y: height * 0.76)
        CATransaction.commit()
    }

    private func buildClassification() {
        group(standings, 363, 90)
        plate(standings, night, 0, 0, 342, 90, 21)
        plate(standings, accent, 0, 0, 6, 90, 21)
        plate(standings, ink(0xf5f9ff, 0.28), 161, 13, 1.5, 64, 15)
        positionKey = text(standings, "POSITION", 16, 46, 21, 110, accent)
        positionLabel = text(standings, "", 62, 30, 58, 68, ivory, .number, .center)
        totalCars = text(standings, "", 30, 99, 66, 65, silver, .number)
        timedSession = text(standings,"",44,22,58,138,ivory,.number,.center)
        text(standings, "LAP", 16, 206, 21, 105, silver)
        lap = text(standings, "", 62, 183, 58, 55, ivory, .number, .center)
        totalLaps = text(standings, "", 30, 244, 66, 90, silver, .number)
        for i in 0..<3 {
            plate(standings, accent, 304 + CGFloat(i)*8, 16, 4, 12, 3)
        }
        plate(standings, graphite, 0, 94, 305, 37, 9)
        session = text(standings,"",17,22,112,170,ivory)
        moisture = text(standings,"",17,184,112,108,cyan,.label,.right)
    }

    private func buildIntervals() {
        // Give the two mirrors an unobstructed horizon even on a split screen.
        group(classification,297,211)
        plate(classification,deep,0,0,297,30)
        text(classification,"POS",14,12,15,41,silver)
        text(classification,"DRIVER",14,70,15,89,silver)
        text(classification,"INTERVAL",14,179,15,104,silver,.label,.right)
        for k in 0..<5 {
            let y=32+CGFloat(k)*36
            let base=plate(classification,night,0,y,297,35)
            let stripe=plate(classification,accent,52,y+6,5,23)
            let rank=text(classification,"",23,2,y+17,44,ivory,.number,.center)
            let name=text(classification,"",21,69,y+17,55)
            let number=text(classification,"",16,121,y+17,31,silver,.digits,.right)
            let ring=CGPath(ellipseIn:CGRect(x:165,y:y+5,width:25,height:25),transform:nil)
            _ = stroke(ring,in:classification,fill:deep)
            let tyre=text(classification,"",16,165,y+17,25,ivory,.label,.center)
            let gap=text(classification,"",17,190,y+17,93,ivory,.digits,.right)
            intervals.append(IntervalRow(base:base,stripe:stripe,rank:rank,number:number,name:name,tyre:tyre,gap:gap))
        }
    }

    private func updateIntervals(_ race:Race, _ car:Car, _ selection:Int) {
        // Follow the five adjacent positions. Each interval is to the next
        // car ahead at the most recent timing loop passed by both drivers.
        let order=race.cars.sorted { a,b in a.place==b.place ? a.i<b.i : a.place<b.place }
        let first=max(0,min(car.place-3,order.count-intervals.count))
        for (j,row) in intervals.enumerated() {
            let k=first+j
            guard order.indices.contains(k) else {continue}
            let other=order[k], driver=Grid.index(other.i,selection)
            let entry=Grid.entries[driver]
            let own=other.i==car.i
            let tint=own ? deep:ivory
            row.base.fillColor=own ? accent:night
            row.stripe.fillColor=teamColors[driver]
            row.rank.foregroundColor=tint;row.name.foregroundColor=tint
            row.number.foregroundColor=own ? deep:silver
            row.rank.show(String(other.place))
            row.name.show(entry.code)
            row.number.show(String(entry.number))
            row.tyre.foregroundColor=other.compound==1 ? red:other.compound==3 ? cyan:ivory
            row.tyre.show(other.compound==1 ? "S":other.compound==3 ? "W":"H")
            row.gap.foregroundColor=tint
            if other.inPit {row.gap.show("PIT");row.gap.foregroundColor=own ? deep:cyan}
            else if k==0 {row.gap.show("LEADER")}
            else if order[k-1].d-other.d>=track.length {
                let laps=Int((order[k-1].d-other.d)/track.length)
                row.gap.show(laps==1 ? "+1 LAP":"+\(laps) LAPS")
            }
            else if let delta=race.gapSeconds(order[k-1],other),delta>=0 {
                row.gap.show(String(format:"+%.3f",delta))
            } else {row.gap.show("—")}
        }
    }

    private func buildTiming() {
        group(timer, 316, 104)
        plate(timer, night, 9, 0, 292, 63, 15)
        plate(timer, graphite, 0, 63, 292, 41, 9)
        plate(timer, accent, 305, 0, 11, 4)
        text(timer, "LAP TIME", 16, 41, 32, 96, silver)
        clock = text(timer, "", 32, 121, 32, 159, ivory, .digits, .right)
        text(timer, "BEST LAP", 16, 31, 84, 96, silver)
        record = text(timer, "", 21, 125, 84, 145, accent, .digits, .right)
    }

    private func buildDashboard() {
        group(instruments, 383, 191)
        plate(instruments, night, 11, 0, 338, 145, 34)
        plate(instruments, graphite, 0, 145, 338, 46, 11)
        for i in 0..<21 {
            let segment = plate(instruments, graphite, 61 + CGFloat(i) * 14.4, 15, 11, 10, 2.5)
            tach.append(segment)
        }
        speedText = text(instruments, "", 117, 15, 83, 214, ivory, .number, .center)
        text(instruments, "KM/H", 17, 209, 118, 62, silver)
        plate(instruments, accent, 259, 40, 82, 91, 21)
        gear = text(instruments, "", 76, 259, 82, 96, deep, .number, .center)
        let bolt = CGMutablePath()
        bolt.addLines(between: [CGPoint(x: 35, y: 156), CGPoint(x: 24, y: 170), CGPoint(x: 32, y: 170),
                                CGPoint(x: 29, y: 180), CGPoint(x: 42, y: 165), CGPoint(x: 34, y: 165),
                                CGPoint(x: 39, y: 156)])
        bolt.closeSubpath()
        _ = stroke(bolt, in: instruments, fill: accent)
        text(instruments, "ERS", 17, 50, 168, 65)
        plate(instruments, ink(0x6b7482, 0.68), 119, 163, 89, 9)
        boostBar.anchorPoint = .zero
        boostBar.position = CGPoint(x: 119, y: 163)
        boostBar.backgroundColor = accent
        instruments.addSublayer(boostBar)
        boost = text(instruments, "", 16, 212, 168, 53, ivory, .label, .right)
        boostPlate = plate(instruments, keycap, 274, 155, 50, 26, 6)
        hint = text(instruments, "SHIFT", 13, 272, 168, 59, ivory, .label, .center)
    }

    private func buildTelemetry() {
        // Separate the optional overtake allowance from manual ERS boost.
        energyPlate=plate(instruments,night,62,-108,165,37,9)
        energyMode=text(instruments,"",16,65,-90,164,silver,.label,.center)
        aeroPlate=plate(instruments,night,232,-108,161,37,9)
        aeroMode=text(instruments,"",16,234,-90,164,silver,.label,.center)
        plate(instruments,graphite,46,-67,338,63,15)
        let ring = CGPath(ellipseIn:CGRect(x:72,y:-51,width:30,height:30),transform:nil)
        tyreRing = stroke(ring,in:instruments,fill:deep,edge:ivory,width:3)
        tyre = text(instruments,"",19,72,-36,30,ivory,.label,.center)
        text(instruments,"TYRE",14,105,-49,64,silver,.label,.center)
        temperature = text(instruments,"",19,105,-26,64,ivory,.label,.center)
        text(instruments,"WEAR",14,171,-49,63,silver,.label,.center)
        wear = text(instruments,"",19,171,-26,63,ivory,.label,.center)
        text(instruments,"FUEL",14,238,-49,71,silver,.label,.center)
        fuel = text(instruments,"",19,238,-26,71,ivory,.label,.center)
        text(instruments,"DMG",14,312,-49,64,silver,.label,.center)
        damage = text(instruments,"",19,312,-26,64,ivory,.label,.center)
    }

    // Keep the map, circuit elevation samples and car markers on the same track.
    func replaceTrack(_ track: Track) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.track=track
        map.removeFromSuperlayer()
        map.sublayers=nil
        mapScale=1;mapOrigin = .zero
        buildMap()
        setNeedsLayout()
        CATransaction.commit()
    }

    private func point(_ d: Double) -> CGPoint {
        let p = track.at(d)
        return CGPoint(x: mapOrigin.x + CGFloat(p.z) * mapScale, y: mapOrigin.y - CGFloat(p.x) * mapScale)
    }

    private func buildMap() {
        let path = CGMutablePath()
        for i in 0..<600 {
            let p = point(track.length * Double(i) / 600)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        let box = path.boundingBoxOfPath
        mapScale = 231 / max(box.width, box.height)
        mapOrigin = CGPoint(x: 17 - mapScale * box.minX, y: 17 - mapScale * box.minY)
        group(map, 34 + box.width * mapScale, 34 + box.height * mapScale)
        var transform = CGAffineTransform(a: mapScale, b: 0, c: 0, d: mapScale, tx: mapOrigin.x, ty: mapOrigin.y)
        let line = path.copy(using: &transform)!
        let outer = stroke(line, in: map, edge: ink(0x05090f, 0.83), width: 11)
        outer.shadowRadius = 4
        outer.shadowColor = deep
        outer.shadowOpacity = 0.72
        outer.shadowOffset = CGSize(width: 0, height: 2)
        outer.shadowPath = line.copy(strokingWithWidth: 11, lineCap: .round, lineJoin: .round, miterLimit: 1)
        _ = stroke(line, in: map, edge: ivory, width: 4)
        let finish = point(0)
        for i in 0..<2 {
            for j in 0..<6 {
                plate(map, (i+j).isMultiple(of: 2) ? deep : ivory,
                      finish.x + CGFloat(i*4 - 4), finish.y + CGFloat(j*4 - 12), 4, 4)
            }
        }
        // The local driver always stays on top when the field bunches up.
        selectedCar = -1
        dots = (0..<Grid.count).map { i in
            let marker = CAShapeLayer()
            let r: CGFloat = i == index ? 10 : 5
            marker.bounds = CGRect(x: -r, y: -r, width: r*2, height: r*2)
            marker.path = CGPath(ellipseIn: marker.bounds, transform: nil)
            marker.lineWidth = i == index ? 3 : 2
            marker.strokeColor = deep
            marker.fillColor = i == index ? accent : ivory
            marker.zPosition = i == index ? 3 : 1
            map.addSublayer(marker)
            return marker
        }
    }

    private func buildSignals() {
        group(startRack, 398, 86)
        plate(startRack, night, 0, 0, 378, 86, 20)
        for i in 0..<5 {
            let circle = CGPath(ellipseIn: CGRect(x: 34 + i*70, y: 18, width: 50, height: 50), transform: nil)
            let light = stroke(circle, in: startRack, fill: graphite, edge: ink(0xeef2ff, 0.2), width: 2)
            light.shadowPath = circle
            light.shadowColor = red
            light.shadowOffset = .zero
            light.shadowRadius = 12
            lamps.append(light)
        }
        group(status, 374, 77)
        plate(status, accent, 0, 0, 356, 77, 18)
        statusText = text(status, "", 51, 12, 38, 346, deep, .number, .center)
        group(warning, 214, 52)
        plate(warning, deep, 0, 0, 202, 52, 12)
        plate(warning, red, 0, 0, 6, 52, 12)
        plate(warning, red, 196, 0, 6, 52, 12)
        text(warning, "BRAKE", 37, 7, 26, 197, ivory, .number, .center)
        for x in [34, 161] {
            for j in 0..<3 { plate(warning, red, CGFloat(x + j*6), 19, 3, 14, 3) }
        }
        status.isHidden = true
        warning.isHidden = true
        group(raceControl,292,52)
        flagPlate=plate(raceControl,amber,0,0,280,52,12)
        flag = text(raceControl,"",22,12,26,268,deep,.label,.center)
        raceControl.isHidden=true
    }

    private func formatted(_ seconds: Double) -> String {
        let ms = max(0, Int((seconds * 1000).rounded()))
        return String(format: "%d:%02d.%03d", ms / 60000, (ms / 1000) % 60, ms % 1000)
    }

    private func signals(_ car: Car, _ race: Race, _ countdown: Double, _ players: Int) {
        startRack.isHidden = countdown <= 0
        if countdown > 0 {
            let n = min(5, max(0, Int((3.62 - countdown) / 0.61)))
            if n != lit {
                for (i, lamp) in lamps.enumerated() {
                    lamp.fillColor = i < n ? red : graphite
                    lamp.shadowOpacity = i < n ? 0.95 : 0
                }
                lit = n
            }
        }
        var message = ""
        if car.finish > 0 && players == 2 {
            message = "FINISH    P\(car.pos)"
        } else if countdown <= 0 && race.time < 1.1 {
            message = "GO"
        } else if car.lastLap > 0 && car.lapTime < 2.8 && car.finish == 0 {
            message = "LAST   " + formatted(car.lastLap)
        }
        status.isHidden = message.isEmpty
        statusText.show(message)
        // Look ahead by roughly half a second. Hysteresis keeps the cue stable
        // if the driver tracks the advisory speed on a long tightening bend.
        let margin = car.v - race.speedLimit(car.d + 0.46 * car.v)
        brakingCue = countdown <= 0 && car.finish == 0 && !car.inPit && car.v > 18 && margin > (brakingCue ? -1 : 1.6)
        warning.isHidden = !brakingCue

        var note="", tint=amber
        if countdown <= 0 && car.finish == 0 {
            if car.pitTime>0 {
                note=String(format:"SERVICE   %.1f s",car.pitTime);tint=cyan
            } else if car.inPit {
                note="PIT LANE";tint=cyan
            } else if race.safetyCar>0 {
                note="VSC   \(Int(ceil(race.safetyCar))) s"
            } else if race.yellow>0 {
                note="YELLOW FLAG"
            } else if car.pitRequested {
                note="BOX THIS LAP";tint=cyan
            } else if car.puncture {
                note="PUNCTURE    PIT [\(index==0 ? "B":"J")]"
            } else if car.penalty>0 {
                note=String(format:"PENALTY   +%.1f s",car.penalty)
            }
        }
        raceControl.isHidden=note.isEmpty
        flag.show(note)
        flagPlate.fillColor=tint
    }

    private func telemetry(_ car:Car,_ race:Race,_ event:String,_ qualifying:Bool,_ roundIndex:Int) {
        let timed = qualifying || event=="trial"
        let straight=car.activeAero>0.5
        aeroPlate.fillColor=straight ? cyan:night
        aeroMode.foregroundColor=straight ? deep:silver
        aeroMode.show(straight ? "STRAIGHT MODE":"CORNER MODE")
        energyPlate.fillColor=car.overtake ? accent:night
        energyMode.foregroundColor=car.overtake ? deep:silver
        energyMode.show(car.overtake ? "OVERTAKE":car.boosting ? "BOOST ACTIVE":"ERS BOOST")
        positionKey.show(timed ? "SESSION":"POSITION")
        positionLabel.isHidden=timed;totalCars.isHidden=timed
        timedSession.show(timed ? (qualifying ? "QUALI":"TRIAL"):"")
        switch event {
        case "championship","career":session.show("ROUND \(roundIndex+1)  /  \(event=="career" ? 3:4)")
        case "split":session.show("PLAYER \(index+1)")
        case "network":session.show("NETWORK RACE")
        case "weekend":session.show("RACE WEEKEND")
        case "trial":session.show("TIME TRIAL")
        default:session.show("GRAND PRIX")
        }
        let water = Int((track.water(car.d,car.x,race.wetness)*100).rounded())
        moisture.show(water==0 ? "DRY" : "WET  \(water)%")
        moisture.foregroundColor = water==0 ? silver:cyan
        tyreRing.strokeColor = car.compound==1 ? red : car.compound==3 ? cyan:ivory
        tyre.show(car.compound==1 ? "S" : car.compound==3 ? "W":"H")
        temperature.show("\(Int(car.temperature.rounded()))°C")
        temperature.foregroundColor = car.temperature>115 ? amber:ivory
        wear.show("\(Int((car.wear*100).rounded()))%")
        wear.foregroundColor=car.puncture ? red:car.wear>0.7 ? amber:ivory
        fuel.show(String(format:"%.1f kg",car.fuel))
        fuel.foregroundColor=car.fuel<1 ? amber:ivory
        let severity=max(car.damage,car.wingDamage,car.engineDamage)
        damage.show("\(Int((severity*100).rounded()))%")
        damage.foregroundColor=severity>0.7 ? red:severity>0.3 ? amber:ivory
    }

    func update(race: Race, countdown: Double, players: Int, best: Double,
                event:String = "solo",qualifying:Bool = false,roundIndex:Int = 0,driverIndex:Int? = nil,selection:Int = 0) {
        let local=driverIndex ?? index
        guard race.cars.indices.contains(local) else { return }
        let now = CACurrentMediaTime()
        let reset = race.time < lastClock || countdown > lastCountdown || lastGeneration != race.generation || selection != selectedCar
        let launch = countdown <= 0 && lastCountdown > 0
        if now < nextRefresh && !reset && !launch { return }
        nextRefresh = now + 1.0 / 30.0 - 0.001
        lastClock = race.time
        lastCountdown = countdown
        if now >= nextPadCheck || reset {
            padConnected = GCController.controllers().contains {
                $0.extendedGamepad != nil && (players == 1 || $0.playerIndex.rawValue == index)
            }
            nextPadCheck = now + 1
        }
        let car = race.cars[local]
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        lastGeneration=race.generation
        selectedCar=selection
        classification.isHidden=race.timeTrial
        if !race.timeTrial && (reset || launch || now>=nextInterval) {
            nextInterval=now+0.12
            updateIntervals(race,car,selection)
        }
        positionLabel.show(String(format: "%02d", car.place))
        totalCars.show("/  \(race.cars.count)")
        telemetry(car,race,event,qualifying,roundIndex)
        lap.show(String(car.lap))
        totalLaps.show("/  \(race.laps)")
        clock.show(formatted(car.lapTime))
        let fastest = best > 0 && car.bestLap > 0 ? min(best, car.bestLap) : max(best, car.bestLap)
        record.show(fastest > 0 ? formatted(fastest) : "–:––.–––")
        speedText.show(String(Int((car.v * 3.6).rounded())))
        gear.show(String(car.gear))
        let n = Int((car.rpm * Double(tach.count)).rounded())
        if lastRPM != n {
            for (i, segment) in tach.enumerated() {
                segment.fillColor = i >= n ? darkSegment : (i < 14 ? accent : (i < 18 ? amber : red))
            }
            lastRPM = n
        }
        boostBar.bounds = CGRect(x: 0, y: 0, width: car.boost * 89, height: 9)
        boost.show("\(Int((100 * car.boost).rounded()))%")
        let shift = players == 1 ? "SHIFT" : (index == 0 ? "L SHIFT" : "R SHIFT")
        hint.show(car.boosting ? "ON" : (padConnected ? "A" : shift))
        hint.foregroundColor = car.boosting ? deep : ivory
        boostPlate.fillColor = car.boosting ? accent : keycap
        for i in dots.indices {
            let slot = i==index ? local : i==local ? index : i
            let dot = dots[slot]
            if !race.cars.indices.contains(i) {dot.isHidden=true;continue}
            let driver=race.cars[i]
            dot.isHidden = race.timeTrial && driver.i != local
            dot.position = point(driver.d)
            if reset {
                let human=driver.i<2 && (players>1 || event=="network")
                if driver.i==local {
                    dot.fillColor=accent;dot.zPosition=3
                } else {
                    dot.fillColor=human ? (index==0 ? cyan:lime):teamColors[Grid.index(driver.i,selection)]
                    dot.zPosition=human ? 2:1
                }
            }
        }
        signals(car, race, countdown, event=="network" ? 2:players)
    }
}
