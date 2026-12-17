import AppKit

/// A campaign is saved at contract signing and after each classified race.
/// A race in progress can be retried without paying the same round twice.
final class DriverCareer {
    struct Entry {
        fileprivate let season: Int
        fileprivate let team: Int
        let roundIndex: Int
        let points: [Int]
        var weather: Int {contracts[team].weather[roundIndex]}
        var livery: Int {contracts[team].livery}
    }

    private let defaults: UserDefaults
    private let key = "driverCareer.v1"
    private var profile = CareerProfile()
    private var sheet: CareerView?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey:key),
           var decoded = try? JSONDecoder().decode(CareerProfile.self,from:data) {
            // Earlier seasons stored ten classified drivers. Preserve their
            // points, contract tier and progress. New seats start on zero.
            if decoded.points.count==10 {
                decoded.points += Array(repeating:0,count:Grid.count-10)
            }
            if decoded.isValid {profile = decoded}
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(profile) {defaults.set(data,forKey:key)}
    }

    /// Return true while a gamepad is navigating the career sheet.
    func command(_ action:String) -> Bool {
        guard let sheet else {return false}
        sheet.command(action)
        return true
    }

    func present(on window: NSWindow?, start: @escaping (Entry) -> Void) {
        guard let window, sheet == nil, window.attachedSheet == nil else {return}
        let scale = min(1.25, (window.frame.width-30)/960, (window.frame.height-55)/600)
        let frame = NSRect(x:0,y:0,width:960*scale,height:600*scale)
        let panel = NSPanel(contentRect:frame,styleMask:[.titled,.fullSizeContentView],
                            backing:.buffered,defer:false)
        panel.title = "Driver Career"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isReleasedWhenClosed = false
        panel.appearance = NSAppearance(named:.darkAqua)
        let view = CareerView(frame:frame,profile:profile)
        sheet = view
        panel.contentView = view
        view.dismiss = { [weak panel] accept in
            guard let panel, let owner = panel.sheetParent else {return}
            owner.endSheet(panel,returnCode:accept ? .OK:.cancel)
        }
        window.beginSheet(panel) { [weak self] response in
            guard let self, let view = self.sheet else {return}
            self.sheet = nil
            guard response == .OK, let entry = self.sign(view.selected) else {return}
            start(entry)
        }
        panel.makeFirstResponder(view)
    }

    // Driver development is permanent, while standings are per season.
    func sign(_ team:Int) -> Entry? {
        guard contracts.indices.contains(team), profile.canJoin(team) else {return nil}
        if profile.complete {profile.nextSeason()}
        if profile.team == nil {
            profile.team = team
            save()
        }
        guard profile.team == team else {return nil}
        return Entry(season:profile.season,team:team,roundIndex:profile.results.count,points:profile.points)
    }

    func record(_ entry: Entry, place: Int, points: [Int], places: [Int] = []) {
        guard entry.season == profile.season, entry.team == profile.team,
              entry.roundIndex == profile.results.count, !profile.complete,
              (1...Grid.count).contains(place), points.count == Grid.count, points.allSatisfy({(0...75).contains($0)}) else {return}
        let contract = contracts[entry.team]
        let earned = points[0] - entry.points[0]
        guard (0...25).contains(earned) else {return}
        let target = place <= contract.objective
        let position = 1 + points.indices.dropFirst().filter {
            points[$0] > points[0] || (points[$0] == points[0] && places.count == Grid.count && places[$0] < place)
        }.count
        let title = position == 1 && entry.roundIndex == 2
        let reputation = 3 + earned/3 + (target ? 5 : 0) + (title ? 8 : 0)
        let payout = contract.pay + earned*50 + (target ? contract.bonus : 0) + (title ? 5000 : 0)
        profile.results.append(ResultLine(place:place,payout:payout,points:earned,reputation:reputation))
        profile.points = points
        profile.position = position
        profile.credits += payout
        profile.reputation += reputation
        profile.starts += 1
        if place == 1 {profile.wins += 1}
        if title {profile.titles += 1}
        save()
    }
}

private struct CareerProfile: Codable {
    var season = 1, starts = 0, wins = 0, titles = 0
    var credits = 0, reputation = 0, position = 0
    var team: Int?
    var results = [ResultLine]()
    var points = [Int](repeating:0,count:Grid.count)
    var complete: Bool {results.count == 3}
    var isValid: Bool {
        season > 0 && points.count == Grid.count && results.count <= 3 &&
        (team.map {contracts.indices.contains($0)} ?? results.isEmpty) &&
        points.allSatisfy {(0...75).contains($0)} && (0...Grid.count).contains(position) &&
        [credits,reputation,wins,starts,titles].allSatisfy { (0...1_000_000_000).contains($0) }
    }
    func canJoin(_ team:Int) -> Bool {reputation >= contracts[team].minimum}
    var recommendedTeam:Int {
        offers.filter{canJoin($0)}.max{contracts[$0].pay<contracts[$1].pay} ?? 0
    }
    mutating func nextSeason() {
        season += 1
        results.removeAll()
        points = [Int](repeating:0,count:Grid.count)
        position = 0
        team = nil
    }
}

private struct ResultLine: Codable {
    let place, payout, points, reputation: Int
}

private struct Contract {
    let livery, minimum, objective, pay, bonus: Int
    let weather: [Int]
    var name:String {Grid.entries[livery].team}
    var number:String {String(Grid.entries[livery].number)}
    var color:Int {Grid.entries[livery].color}
}

// Preserve the three original offer IDs to keep signed contracts usable.
// Reputation and rewards are game rules, independent of actual team finances.
private let contracts = [
    Contract(livery:8,minimum:0,objective:8,pay:800,bonus:1200,weather:[0,1,0]),
    Contract(livery:2,minimum:30,objective:5,pay:1600,bonus:2400,weather:[1,0,3]),
    Contract(livery:0,minimum:70,objective:3,pay:3200,bonus:4800,weather:[3,2,3]),
    Contract(livery:14,minimum:0,objective:12,pay:700,bonus:900,weather:[1,0,0]),
    Contract(livery:20,minimum:0,objective:15,pay:600,bonus:800,weather:[0,0,3]),
    Contract(livery:18,minimum:8,objective:10,pay:900,bonus:1300,weather:[3,0,1]),
    Contract(livery:16,minimum:12,objective:9,pay:1100,bonus:1500,weather:[0,3,0]),
    Contract(livery:10,minimum:16,objective:8,pay:1200,bonus:1700,weather:[1,3,0]),
    Contract(livery:12,minimum:22,objective:6,pay:1400,bonus:2100,weather:[2,1,0]),
    Contract(livery:4,minimum:40,objective:4,pay:2200,bonus:2900,weather:[3,1,2]),
    Contract(livery:6,minimum:55,objective:3,pay:2600,bonus:3600,weather:[1,3,2])
]
private let offers=contracts.indices.sorted {
    let a=contracts[$0], b=contracts[$1]
    return a.minimum==b.minimum ? $0<$1 : a.minimum<b.minimum
}

private final class CareerView: NSView {
    private var profile: CareerProfile
    private(set) var selected: Int
    var dismiss: ((Bool)->Void)?
    private let routes: [NSBezierPath]
    private var pending = false
    private var hovered = -1
    private let backButton=contracts.count, signButton=contracts.count+1
    private var hits: [(Int,CGRect)] = []
    private let lime = ink(0xd4ff34), ivory = ink(0xf7f9fa), mist = ink(0xacbccb), navy = ink(0x0b1018)
    private let schedule = ["Riviera","Mont Azure","Cap Soleil"]
    private let skies = ["Clear","Damp","Rain","Dynamic"]
    override var isFlipped: Bool {true}
    override var acceptsFirstResponder: Bool {true}

    init(frame: NSRect,profile: CareerProfile) {
        self.profile = profile
        selected = profile.team ?? profile.recommendedTeam
        routes = (0..<3).map(Self.route)
        super.init(frame:frame)
        bounds = NSRect(x:0,y:0,width:960,height:600)
        setAccessibilityLabel("Driver career, season \(profile.season)")
    }
    required init?(coder:NSCoder) {nil}

    private static func route(_ index:Int) -> NSBezierPath {
        let path = NSBezierPath()
        let name = (index == 0 ? "" : "c\(index)-") + "track.bin"
        guard let url = Bundle.main.resourceURL?.appendingPathComponent(name),
              let data = try? Data(contentsOf:url),data.count == 48000 else {return path}
        data.withUnsafeBytes { raw in
            for i in stride(from:0,to:6000,by:20) {
                let p = raw.loadUnaligned(fromByteOffset:i*8,as:SIMD2<Float>.self)
                let point = CGPoint(x:CGFloat(p.x),y:CGFloat(p.y))
                if i == 0 {path.move(to:point)} else {path.line(to:point)}
            }
        }
        path.close()
        return path
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach {removeTrackingArea($0)}
        addTrackingArea(NSTrackingArea(rect:bounds,options:[.activeInKeyWindow,.mouseMoved,.mouseEnteredAndExited],
                                       owner:self,userInfo:nil))
    }
    private func target(_ e:NSEvent) -> Int {
        let p = convert(e.locationInWindow,from:nil)
        return hits.first(where:{$0.1.contains(p)})?.0 ?? -1
    }
    override func mouseMoved(with e:NSEvent) {
        let new = target(e)
        if new != hovered {
            hovered = new
            (hovered < 0 ? NSCursor.arrow:NSCursor.pointingHand).set()
            needsDisplay = true
        }
    }
    override func mouseExited(with e:NSEvent) {hovered = -1; NSCursor.arrow.set(); needsDisplay = true}
    override func mouseDown(with e:NSEvent) {
        let hit = target(e)
        if hit == signButton {command("select")}
        else if hit == backButton {command("back")}
        else if contracts.indices.contains(hit) {selected = hit;needsDisplay = true}
    }
    override func keyDown(with e:NSEvent) {
        switch e.keyCode {
        case 36,49,76: if !e.isARepeat {command("select")}
        case 53: command("back")
        case 123: command("left")
        case 124,48: command("right")
        case 126: command("up")
        case 125: command("down")
        default: super.keyDown(with:e)
        }
    }
    func command(_ action:String) {
        guard !pending else {return}
        switch action {
        case "select","space":
            if profile.complete {
                profile.nextSeason()
                selected = profile.recommendedTeam
                hovered = -1
            } else {
                pending = true
                NSCursor.arrow.set()
                dismiss?(true)
            }
        case "back","pause":
            pending = true
            NSCursor.arrow.set()
            dismiss?(false)
        case "left","up","right","down":
            guard profile.team == nil else {return}
            let choices=offers.filter{profile.canJoin($0)}
            let current=choices.firstIndex(of:selected) ?? 0
            let step = action=="up" ? -2 : action=="down" ? 2 : action=="left" ? -1:1
            selected=choices[(current+choices.count+step)%choices.count]
        default: return
        }
        needsDisplay = true
    }

    private func fill(_ rect: CGRect, _ tint:NSColor, _ radius:CGFloat=0) {
        tint.setFill()
        NSBezierPath(roundedRect:rect,xRadius:radius,yRadius:radius).fill()
    }
    private func label(_ value:String, _ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ tint:NSColor,
                       display:Bool=false,end:Bool=false,spacing:CGFloat=0) {
        let face = display ? "BarlowCondensed-ExtraBoldItalic" : "Barlow-Bold"
        let font = NSFont(name:face,size:size) ?? .boldSystemFont(ofSize:size)
        let attr:NSAttributedString = NSAttributedString(string:value,attributes:[
            .font:font,.foregroundColor:tint,.kern:spacing])
        let width = attr.size().width
        attr.draw(at:NSPoint(x:x-(end ? width:0),y:y-attr.size().height/2))
    }
    private func map(_ i:Int, _ rect:CGRect, _ color:NSColor) {
        let route = routes[i]
        let b = route.bounds
        guard b.width > 0 && b.height > 0 else {return}
        let scale = min(rect.width/b.width,rect.height/b.height)
        NSGraphicsContext.saveGraphicsState()
        let tx = NSAffineTransform()
        tx.translateX(by:rect.midX,yBy:rect.midY)
        tx.scale(by:scale)
        tx.translateX(by:-b.midX,yBy:-b.midY)
        tx.concat()
        color.setStroke()
        route.lineWidth = 2.0/scale
        route.lineJoinStyle = .round
        route.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    override func draw(_ dirtyRect:NSRect) {
        hits.removeAll(keepingCapacity:true)
        let team = contracts[selected]
        let paint = ink(team.color)
        let signing = profile.team == nil
        let heading = profile.complete ? (profile.position == 1 ? "CHAMPION" : "SEASON COMPLETE") : "DRIVER CAREER"
        fill(bounds,navy)
        let title = CGRect(x:0,y:0,width:960,height:152)
        NSGradient(starting:ink(0x111c2b),ending:paint.blended(withFraction:0.77,of:navy) ?? navy)?.draw(in:title,angle:5)
        let slashes = NSBezierPath()
        for i in 0..<9 {
            let x = CGFloat(418+i*12)
            slashes.move(to:CGPoint(x:x,y:152))
            slashes.line(to:CGPoint(x:x+55,y:0))
        }
        paint.withAlphaComponent(0.19).setStroke()
        slashes.lineWidth = 6
        slashes.stroke()
        label("APEX    /    SEASON  \(String(format:"%02d",profile.season))",34,43,13,lime,spacing:1.9)
        label(heading,30,92,56,ivory,display:true)
        let stats = [("STARTS",profile.starts),("WINS",profile.wins),("TITLES",profile.titles),("CREDITS",profile.credits)]
        for (i,stat) in stats.enumerated() {
            let x:CGFloat = [614,696,782,924][i]
            label(stat.0,x,57,12,mist,end:true,spacing:1.1)
            label(stat.1.formatted(),x,93,33,ivory,display:true,end:true)
        }

        label(signing ? "CHOOSE A CONTRACT" : "TEAM CONTRACT",34,182,14,ivory,spacing:1.3)
        label("\(profile.reputation) REP",422,182,14,lime,end:true,spacing:0.7)
        for (slot,i) in offers.enumerated() {
            let c=contracts[i]
            let active = selected == i, available = profile.canJoin(i)
            let x=34+CGFloat(slot%2)*197
            let y=205+CGFloat(slot/2)*39
            let box = CGRect(x:x,y:y,width:191,height:35)
            if signing && available {hits.append((i,box))}
            let tone=active ? navy:available ? ivory:ink(0x9ba8b6)
            fill(box,active ? lime:hovered==i ? ink(0x283648):ink(0x151d28),4)
            fill(CGRect(x:x,y:y,width:5,height:35),ink(c.color),2)
            label(c.name,x+13,y+17,14,tone)
            let badge = available ? "#"+c.number : "\(c.minimum) REP"
            label(badge,x+181,y+17,11,active ? navy:mist,end:true,spacing:0.2)
        }
        label("#  RACE NUMBER",414,417,10,mist,end:true,spacing:0.9)

        label("RACE CALENDAR",460,182,14,ivory,spacing:1.3)
        let standing = profile.position == 0 ? "0 PTS" : "P\(profile.position)    /    \(profile.points[0]) PTS"
        label(standing,926,182,14,lime,end:true,spacing:0.5)
        for i in 0..<3 {
            let y = CGFloat(205+i*79)
            let active = i == profile.results.count
            let result = profile.results.indices.contains(i) ? profile.results[i] : nil
            let box = CGRect(x:460,y:y,width:466,height:69)
            fill(box,active ? ink(0x222e38):ink(0x151d28),5)
            map(i,CGRect(x:476,y:y+11,width:78,height:47),active ? lime : mist)
            label(schedule[i],574,y+22,18,ivory)
            label("R0\(i+1)     /     \(skies[team.weather[i]])",574,y+46,13,mist)
            if let result {
                label("P\(result.place)    +\(result.points) PTS",908,y+24,14,ivory,end:true)
                label("+\(result.payout.formatted()) CR     +\(result.reputation) REP",908,y+46,12,lime,end:true)
            } else {
                label(active ? "UP NEXT" : "PENDING",908,y+34,12,active ? lime : mist,end:true,spacing:0.7)
            }
        }
        label("\(team.name)   /   \(team.pay.formatted()) CR per race   /   +50 CR per point",34,455,14,ivory)
        label("Top \(team.objective) bonus   +\(team.bonus.formatted()) CR",34,475,13,mist)
        if let index = offers.first(where:{contracts[$0].minimum > profile.reputation}) {
            let next = contracts[index]
            label("Earn \(next.minimum - profile.reputation) more REP to unlock \(next.name).",34,494,13,mist)
        } else {
            label("All teams are available for your next contract.",34,494,13,mist)
        }
        let note = profile.complete ? "Season saved. New offers reflect your reputation." :
                   signing ? "You'll drive car \(team.number) for all three rounds." : "Your progress saves after each race."
        label(note,460,462,14,ivory)
        label(profile.complete ? "A championship title pays an extra 5,000 CR." : "Each round starts with one qualifying lap.",460,484,13,mist)
        fill(CGRect(x:34,y:510,width:892,height:1),ink(0x2a3543))
        let back = CGRect(x:34,y:528,width:135,height:48)
        let launch = CGRect(x:618,y:528,width:308,height:48)
        hits.append((backButton,back));hits.append((signButton,launch))
        fill(back,hovered == backButton ? ink(0x354153) : ink(0x1c2633),5)
        fill(launch,hovered == signButton ? ivory : lime,5)
        label("Back     ESC",55,552,15,ivory)
        label(signing ? "Use the arrows to choose a team" : "Progress saved on this Mac",190,552,14,mist)
        let action = profile.complete ? "VIEW NEXT SEASON" : signing ? "SIGN & QUALIFY" : "QUALIFY FOR ROUND  \(profile.results.count+1)"
        label(action,639,552,16,navy,spacing:0.55)
        label("↵",902,552,20,navy,end:true)
    }
}

private func ink(_ rgb:Int) -> NSColor {
    NSColor(srgbRed:CGFloat(rgb>>16 & 255)/255,green:CGFloat(rgb>>8 & 255)/255,
            blue:CGFloat(rgb & 255)/255,alpha:1)
}
