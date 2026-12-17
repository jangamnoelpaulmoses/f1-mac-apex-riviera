import AppKit

private func color(_ hex: Int, _ opacity: CGFloat = 1) -> NSColor {
    NSColor(srgbRed:CGFloat((hex>>16)&255)/255,green:CGFloat((hex>>8)&255)/255,blue:CGFloat(hex&255)/255,alpha:opacity)
}
private let accent = color(0xd4ff34), snow = color(0xfafbf8), muted = color(0xbdc5cf), black = color(0x080d14)
private let cameras = ["Chase","TV pod","Cockpit","Wide chase"]
private let profiles = ["Adaptive 120","Native","Performance"]
private let circuits = ["Riviera","Mont Azure","Cap Soleil","Monza"]
private let weather = ["Clear","Damp","Rain","Dynamic"]
private let lightCycles = ["Golden hour","Midday","Night","Day to night"]
private let weatherSymbols = ["sun.max.fill","cloud.sun.fill","cloud.rain.fill","cloud.sun.rain.fill"]
private let aero = ["Balanced","High downforce","Top speed"]
private let compounds = ["Automatic","Soft","Hard","Full wet"]
private let modes = [
    ("solo","SOLO RACE","play.fill"),
    ("split","SPLIT SCREEN","rectangle.split.2x1.fill"),
    ("weekend","RACE WEEKEND","flag.checkered.2.crossed"),
    ("championship","CHAMPIONSHIP","trophy.fill"),
    ("trial","TIME TRIAL","stopwatch.fill"),
    ("network","NETWORK RACE","network"),
    ("career","DRIVER CAREER","person.crop.circle.fill"),
    ("setupPage","RACE SETUP","wrench.and.screwdriver.fill")
]

final class MenuOverlay: NSView {
    weak var game: Game?
    override var isFlipped: Bool { true }
    private var focus = 0
    private static let seats = Grid.entries.indices.map { "seat-\($0)" }
    var highlightedDriver: Int { Grid.entries.indices.contains(focus) ? focus : (game?.selection ?? 0) }
    private var hits = [(String,CGRect)]()
    private var hover = ""
    private var scale: CGFloat = 1
    private var offset: CGFloat = 0
    private let replayLine = CALayer()
    private var replayWidth: CGFloat = 0
    override var acceptsFirstResponder: Bool {false}
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {true}
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect:bounds,options:[.activeInKeyWindow,.mouseMoved,.mouseEnteredAndExited,.inVisibleRect],owner:self,userInfo:nil))
    }
    private func hit(_ event: NSEvent) -> String {
        let pt = convert(event.locationInWindow,from:nil)
        return hits.first(where:{$0.1.contains(CGPoint(x:pt.x/scale,y:(pt.y-offset)/scale))})?.0 ?? ""
    }
    override func mouseMoved(with event:NSEvent) {
        let current = hit(event)
        if current != hover {
            hover = current
            if current.isEmpty {NSCursor.arrow.set()} else {NSCursor.pointingHand.set()}
            if let i = options.firstIndex(of:current) {focus = i}
            needsDisplay = true
        }
    }
    override func mouseExited(with event:NSEvent) {hover="";NSCursor.arrow.set();needsDisplay = true}
    override func mouseDown(with event:NSEvent) {
        let current = hit(event)
        if game?.mode=="drivers",let i=Self.seats.firstIndex(of:current) {
            focus=i
            game?.command("pick")
        } else if !current.isEmpty {game?.command(current)}
        if let game {window?.makeFirstResponder(game)}
    }
    func resetSelection() {
        focus = game?.mode=="drivers" ? (game?.selection ?? 0):0;hover=""
        replayLine.removeFromSuperlayer()
        NSCursor.arrow.set();needsDisplay = true
    }
    private func finishActions(_ g:Game) -> [String] {
        if g.qualifying {return ["advance","replay","restart","home"]}
        if g.event=="championship" && g.careerEntry != nil {return ["career","replay","home"]}
        if g.event=="championship" && g.roundIndex<3 {return ["advance","replay","home"]}
        if g.event=="network" || g.event=="championship" {return ["home","replay"]}
        return ["restart","replay","home"]
    }
    private var options: [String] {
        guard let g=game else {return ["back"]}
        switch g.mode {
        case "home": return modes.map{$0.0} + ["drivers","controls","photo","settings","audio","fullscreen"]
        case "drivers": return Self.seats + ["back"]
        case "setupPage": return ["circuit","surface","daylight","laps","setup","compound","back"]
        case "paused": return g.event=="network" ? ["pause","home"] : ["pause","restart","controls","settings","home"]
        case "settings": return ["quality","response","motion","camera","audio","stats","fullscreen","back"]
        case "finish": return finishActions(g)
        case "replay": return ["replayPause","replayForward","camera","back","replayBack"]
        default: return ["back"]
        }
    }
    func navigate(_ direction: String) {
        let list = options
        focus %= list.count
        if game?.mode=="drivers" {
            if direction=="select" {
                game?.command(focus==Grid.count ? "back":"pick")
                return
            }
            if focus==Grid.count {
                focus=direction=="up" ? Grid.count-2 : 0
            } else {
                switch direction {
                case "up":focus=focus<2 ? Grid.count:focus-2
                case "down":focus=min(Grid.count,focus+2)
                case "left","right":focus ^= 1
                default:return
                }
            }
            hover=list[focus];needsDisplay=true
            return
        }
        if direction=="select" { game?.command(list[focus]);return }
        if game?.mode=="home" && list[focus]=="drivers" && ["left","right"].contains(direction) {
            game?.command(direction=="left" ? "prev":"next")
            return
        }else if game?.mode=="home" && focus < modes.count {
            switch direction {
            case "up": focus = focus >= 2 ? focus-2 : list.count-1
            case "down": focus = min(modes.count,focus+2)
            case "left","right": focus ^= 1
            default: break
            }
        }else{
            focus = (focus+list.count+(["left","up"].contains(direction) ? -1:1))%list.count
        }
        hover = list[focus];needsDisplay = true
    }
    private func hot(_ action:String) -> Bool {
        hover.isEmpty ? options[focus%options.count]==action : hover==action
    }
    private func rect(_ box: CGRect,_ tint: NSColor,_ radius: CGFloat = 0) {
        tint.setFill();NSBezierPath(roundedRect:box,xRadius:radius,yRadius:radius).fill()
    }
    private func line(_ a: CGPoint,_ b: CGPoint,_ tint: NSColor,_ width: CGFloat = 1) {
        let path = NSBezierPath()
        path.move(to:a);path.line(to:b);path.lineWidth=width;tint.setStroke();path.stroke()
    }
    private func slash(_ x: CGFloat,_ y: CGFloat,_ w: CGFloat,_ h: CGFloat,_ c: NSColor,_ slant: CGFloat) {
        let p=NSBezierPath()
        p.move(to:NSPoint(x:x+slant,y:y));p.line(to:NSPoint(x:x+w+slant,y:y))
        p.line(to:NSPoint(x:x+w,y:y+h));p.line(to:NSPoint(x:x,y:y+h));p.close()
        c.setFill();p.fill()
    }
    // Use the visual cap height as a baseline so the two headline lines align
    // with their icons and stay optically centred on either monitor.
    @discardableResult
    private func label(_ str: String,_ x: CGFloat,_ cy: CGFloat,_ size: CGFloat,_ tint: NSColor = snow,
                       _ kern: CGFloat = 0,display: Bool=false,fit: CGFloat?=nil,align: CGFloat=0,maxWidth: CGFloat?=nil) -> CGFloat {
        let font = NSFont(name:display ? "BarlowCondensed-ExtraBoldItalic":"Barlow-Bold",size:size) ?? .boldSystemFont(ofSize:size)
        let attr: [NSAttributedString.Key:Any] = [.font:font,.foregroundColor:tint,.kern:kern]
        let w = str.size(withAttributes:attr).width
        let width = min(fit ?? w,maxWidth ?? .greatestFiniteMagnitude)
        let cg=NSGraphicsContext.current!.cgContext
        cg.saveGState()
        cg.translateBy(x:x-width*align,y:cy-font.ascender+font.capHeight/2)
        cg.scaleBy(x:width/max(1,w),y:1)
        str.draw(at:.zero,withAttributes:attr)
        cg.restoreGState()
        return width
    }
    private func icon(_ name: String,_ x: CGFloat,_ y: CGFloat,_ size: CGFloat,_ tint: NSColor) {
        let cfg = NSImage.SymbolConfiguration(pointSize:size,weight:.semibold)
        guard let img=NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(cfg) else {return}
        let h = min(size,img.size.height*size*1.2/img.size.width),w = img.size.width*h/img.size.height
        let r=NSRect(x:x-w*0.5,y:y-h*0.5,width:w,height:h)
        let ctx=NSGraphicsContext.current!.cgContext
        ctx.saveGState();ctx.beginTransparencyLayer(auxiliaryInfo:nil)
        img.draw(in:r,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
        tint.setFill();r.fill(using:.sourceIn)
        ctx.endTransparencyLayer();ctx.restoreGState()
    }
    private func logo(_ x: CGFloat,_ y: CGFloat) {
        for i in 0..<3 {slash(x+CGFloat(i)*13,y-16,9.5,32,accent,16)}
        let font=NSFont(name:"Arial-Black",size:44) ?? NSFont.systemFont(ofSize:44,weight:.black)
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.saveGState();ctx.translateBy(x:x+57,y:y+16)
        ctx.concatenate(CGAffineTransform(a:1.11,b:0,c:-0.26,d:1,tx:0,ty:0))
        "APEX".draw(at:NSPoint(x:0,y:-font.ascender),withAttributes:[.font:font,.kern:-2.8,.foregroundColor:snow])
        ctx.restoreGState()
    }
    private func launch(_ action: String,_ title: String,_ x: CGFloat,_ y: CGFloat,_ w: CGFloat,_ symbol: String) {
        let h:CGFloat=70
        let selected = hot(action)
        let tint = selected ? black:snow
        let r = CGRect(x:x,y:y,width:w,height:h)
        hits.append((action,r))
        rect(r,selected ? accent:color(0x121923,0.87),5)
        if !selected {
            color(0xdde5ec,0.29).setStroke()
            let outline=NSBezierPath(roundedRect:r.insetBy(dx:0.7,dy:0.7),xRadius:5,yRadius:5)
            outline.lineWidth=1.4;outline.stroke()
        }
        icon(symbol,x+34,y+h/2,23,tint)
        label(title,x+62,y+h/2,23,tint,0.5)
        if action=="solo" {icon("chevron.right.2",x+w-32,y+h/2,17,tint)}
    }
    private func roundButton(_ action: String,_ symbol: String,_ x: CGFloat,_ cy: CGFloat) {
        let r=CGRect(x:x-30,y:cy-30,width:60,height:60)
        hits.append((action,r))
        rect(r,hot(action) ? accent : color(0x090e16,0.57),30)
        icon(symbol,x,cy,26,hot(action) ? black:snow)
    }
    private func time(_ t: Double)->String {
        if t<=0 {return "—"}
        let ms=Int((t*1000).rounded())
        return String(format:"%d:%02d.%03d",ms/60000,ms/1000%60,ms%1000)
    }
    private func photo(_ x:CGFloat,_ y:CGFloat) {
        let r=CGRect(x:x,y:y-28,width:216,height:56)
        let selected=hot("photo")
        let tint=selected ? black:snow
        hits.append(("photo",r))
        rect(r,selected ? accent:color(0x0c131d,0.87),28)
        icon("photo",x+32,y,22,tint)
        label("CAR PHOTO",x+56,y,17,tint,0.8)
        rect(CGRect(x:x+164,y:y-14,width:31,height:28),tint.withAlphaComponent(0.17),4)
        label("G",x+180,y,16,tint,0,align:0.5)
    }
    private func home(_ g: Game,_ width: CGFloat) {
        let inset = max(width*0.058,(width-2530)/2)
        let right = width-inset
        let fade = NSGradient(colors:[color(0x050911,0.96),color(0x060c15,0.88),color(0x070c15,0.52),color(0x0a1017,0)],
                              atLocations:[0,0.50,0.75,1],colorSpace:.sRGB)!
        fade.draw(from:.zero,to:CGPoint(x:inset+min(990,width*0.55),y:0),options:[.drawsBeforeStartingLocation,.drawsAfterEndingLocation])
        let base = NSGradient(starting:color(0x030710,0.91),ending:color(0x050811,0))!
        base.draw(from:CGPoint(x:0,y:1080),to:CGPoint(x:0,y:820),options:[.drawsBeforeStartingLocation,.drawsAfterEndingLocation])
        logo(inset,80)
        photo(right-443,80)
        roundButton("audio",g.muted ? "speaker.slash.fill":"speaker.wave.2.fill",right-176,80)
        roundButton("settings","slider.horizontal.3",right-103,80)
        roundButton("fullscreen","arrow.up.left.and.arrow.down.right",right-30,80)
        let x=inset, panelWidth=min(598,width*0.34)
        let sx=panelWidth/587
        let cg=NSGraphicsContext.current!.cgContext
        cg.saveGState()
        cg.translateBy(x:x,y:540-540*sx);cg.scaleBy(x:sx,y:sx)
        rect(CGRect(x:4,y:178,width:52,height:4),accent)
        label("FORMULA 1    /    2026",73,180,20,accent,3.8)
        label(circuits[g.circuit].uppercased(),-4,285,187,snow,-4.2,display:true,fit:577)
        label("GRAND PRIX",-2,421,156,snow,-3.6,display:true,fit:583)
        let first=hits.count
        // The course, conditions and distance open the same setup view.
        let detail = hot("setupPage") ? accent:snow
        icon("road.lanes",18,536,25,accent)
        label(String(format:"%.3f KM",g.track.length/1000),45,536,22,detail,0.8)
        icon("flag.checkered",217,536,24,accent)
        label(g.laps==1 ? "1 LAP" : "\(g.laps) LAPS",244,536,22,detail,0.8)
        icon(weatherSymbols[g.surface],392,536,27,accent)
        label(weather[g.surface].uppercased(),420,536,22,detail,0.8)
        hits.append(("setupPage",CGRect(x:2,y:504,width:580,height:58)))
        for (i,mode) in modes.enumerated() {
            launch(mode.0,mode.1,3+CGFloat(i%2)*297,594+CGFloat(i/2)*82,285,mode.2)
        }
        let p1=Grid.entries[g.selection].code, p2=Grid.entries[Grid.index(1,g.selection)].code
        let hints = ["split":"Player 1   /   \(p1)          Player 2   /   \(p2)","weekend":"Set your grid position with one flying lap.",
                     "championship":"Score points across four rounds.",
                     "trial":"Beat your personal best on a clear track.",
                     "network":"Race another Mac on a LAN or by direct IP.",
                     "career":"Qualify and race in a three-round season.",
                     "setupPage":"Choose a track, weather, aerodynamics and tyres."]
        if let mode=modes.first(where:{hot($0.0)}),let hint=hints[mode.0] {
            label(hint,5,943,21,muted)
        }
        for i in first..<hits.count {
            let r=hits[i].1
            hits[i].1 = CGRect(x:x+r.minX*sx,y:540+(r.minY-540)*sx,width:r.width*sx,height:r.height*sx)
        }
        cg.restoreGState()
        let footer:CGFloat=1008
        icon("keyboard",inset+19,footer,31,hot("controls") ? accent:snow)
        label("CONTROLS",inset+55,footer,21,hot("controls") ? accent:snow,1.7)
        hits.append(("controls",CGRect(x:inset-8,y:footer-30,width:210,height:60)))
        let previous=g.circuit==0 ? UserDefaults.standard.double(forKey:"record"):0
        if (g.best>0 || previous>0) && right-inset>1230 {
            line(CGPoint(x:inset+229,y:footer-12),CGPoint(x:inset+229,y:footer+12),color(0xffffff,0.4))
            let caption=g.best>0 ? "BEST LAP   "+time(g.best):"1.2 BEST   "+time(previous)
            label(caption,inset+256,footer,19,muted,1.2)
        }
        let driver=Grid.entries[g.selection]
        let box=CGRect(x:right-623,y:footer-42,width:541,height:84)
        let selected=hot("drivers")
        let paint=color(driver.color)
        roundButton("prev","chevron.left",right-675,footer)
        roundButton("next","chevron.right",right-30,footer)
        hits.append(("drivers",box))
        rect(box,selected ? accent:color(0x090e16,0.85),7)
        rect(CGRect(x:box.minX,y:box.minY+8,width:6,height:68),paint,3)
        let tone=selected ? black:snow
        label(String(driver.number),box.minX+48,footer,49,tone,0,display:true,align:0.5)
        line(CGPoint(x:box.minX+90,y:footer-21),CGPoint(x:box.minX+90,y:footer+21),tone.withAlphaComponent(0.26))
        label(driver.driver.uppercased(),box.minX+113,footer-13,25,tone,0.4,maxWidth:274)
        label((driver.team+"   /   "+driver.model).uppercased(),box.minX+113,footer+18,17,selected ? black:muted,1,maxWidth:273)
        icon("person.2.fill",box.maxX-73,footer-12,22,tone)
        label("DRIVER LIST",box.maxX-73,footer+17,15,tone,0.9,align:0.5)
    }

    private func drivers(_ g:Game,_ width:CGFloat) {
        let x=width/2-637
        let current=Grid.entries[highlightedDriver]
        logo(x,81)
        label("2026    /    FORMULA 1",x+1274,81,22,accent,2.8,align:1)
        label("SELECT DRIVER",x-4,192,97,snow,-1.7,display:true)
        label(current.constructor.uppercased(),x+1274,173,23,snow,1,align:1,maxWidth:635)
        label((current.model+"   /   "+current.engine+" POWER UNIT").uppercased(),x+1274,211,18,muted,1.2,align:1)
        label("CONSTRUCTOR",x+22,280,16,muted,1.7)
        label("CHASSIS",x+267,280,16,muted,1.7)
        label("DRIVERS",x+413,280,16,muted,1.7)
        let pitch:CGFloat=57
        for row in 0..<(Grid.count/2) {
            let base=Grid.entries[row*2]
            let y=303+CGFloat(row)*pitch
            let paint=color(base.color)
            rect(CGRect(x:x,y:y,width:388,height:53),color(0x17212d,0.93),3)
            rect(CGRect(x:x,y:y,width:6,height:53),paint,2)
            label(base.team.uppercased(),x+22,y+26,22,snow,0.45,maxWidth:230)
            label(base.model,x+267,y+26,21,muted,0.3)
            for slot in 0...1 {
                let i=row*2+slot,entry=Grid.entries[i]
                let box=CGRect(x:x+394+CGFloat(slot)*443,y:y,width:437,height:53)
                let key=Self.seats[i],selected=hot(key),tone=selected ? black:snow
                hits.append((key,box))
                rect(box,selected ? accent:color(0x202a39,0.90),3)
                label(String(entry.number),box.minX+17,box.midY,32,selected ? black:paint,0,display:true)
                label(entry.driver,box.minX+69,box.midY,23,tone,0.1,maxWidth:228)
                label(entry.country,box.maxX-60,box.midY,17,selected ? black:muted,1.2,align:1)
                if i==g.selection {icon("checkmark.circle.fill",box.maxX-27,box.midY,20,selected ? black:accent)}
                else if selected {icon("chevron.right",box.maxX-27,box.midY,17,tone)}
            }
        }
        let box=CGRect(x:x,y:960,width:202,height:58)
        hits.append(("back",box))
        rect(box,hot("back") ? accent:color(0x243042),5)
        label("BACK    ESC",box.midX,box.midY,20,hot("back") ? black:snow,0.7,align:0.5)
        label("Use the arrows to browse. Press Return or click a driver to select.",x+239,box.midY,20,muted,maxWidth:640)
        photo(x+901,box.midY)
        label(String(format:"%02d   /   %02d",highlightedDriver+1,Grid.count),x+1274,box.midY,24,snow,1,align:1)
    }
    // Both plots are sampled from the actual terrain and share its start line.
    private func course(_ g:Game,_ x:CGFloat,_ y:CGFloat) {
        let track=g.track
        label(circuits[g.circuit].uppercased(),x,y,51,snow,0,display:true)
        label(String(format:"%.3f KM",track.length/1000),x+494,y+6,24,accent,1,align:1)
        var route = [CGPoint](), heights = [CGFloat]()
        var box = CGRect.null
        for i in 0...500 {
            let pt=track.at(track.length*Double(i)/500)
            let v=CGPoint(x:CGFloat(pt.z),y:-CGFloat(pt.x))
            box=box.union(CGRect(origin:v,size:.zero))
            route.append(v); heights.append(CGFloat(pt.y))
        }
        let mult = min(442/max(1,box.width),268/max(1,box.height))
        let points = route.map { p in
            CGPoint(x:x+247+(p.x-box.midX)*mult,y:y+213+(p.y-box.midY)*mult)
        }
        let path = NSBezierPath()
        path.move(to:points[0])
        for pt in points.dropFirst() {path.line(to:pt)}
        path.close();path.lineJoinStyle = .round
        path.lineWidth=16; color(0x020710).setStroke();path.stroke()
        path.lineWidth=7; snow.setStroke();path.stroke()
        let grid = points[0]
        rect(CGRect(x:grid.x-12,y:grid.y-12,width:24,height:24),black,12)
        rect(CGRect(x:grid.x-8,y:grid.y-8,width:16,height:16),accent,8)
        let high = heights.max()!, low = heights.min()!
        label("ELEVATION CHANGE",x,y+407,18,muted,1.4)
        label(String(format:"%.1f M",high-low),x+494,y+407,19,snow,1,align:1)
        let profile = NSBezierPath()
        for (i,h) in heights.enumerated() {
            let point = CGPoint(x:x+CGFloat(i)*494/500,y:y+512-(h-low)*64/max(1,high-low))
            i==0 ? profile.move(to:point) : profile.line(to:point)
        }
        profile.lineWidth=3;accent.setStroke();profile.stroke()
        profile.line(to:CGPoint(x:x+494,y:y+526));profile.line(to:CGPoint(x:x,y:y+526));profile.close()
        NSGradient(starting:accent.withAlphaComponent(0.26),ending:accent.withAlphaComponent(0.015))?.draw(in:profile,angle:90)
        line(CGPoint(x:x,y:y+526),CGPoint(x:x+494,y:y+526),snow.withAlphaComponent(0.22))
    }

    private func setupPage(_ g:Game,_ width:CGFloat) {
        let x=width/2-590
        logo(x,110)
        label("RACE SETUP",x-3,242,106,snow,-1.5,display:true)
        course(g,x,385)
        let rows = [("circuit","Circuit",circuits[g.circuit]),("surface","Weather",weather[g.surface]),
                    ("daylight","Time of day",lightCycles[g.daylight]),
                    ("laps","Race distance",g.laps==1 ? "1 lap":"\(g.laps) laps"),
                    ("setup","Aerodynamics",aero[g.setup]),("compound","Starting tyres",compounds[g.compound]),
                    ("back","Done","Esc")]
        let right=x+584
        for (i,row) in rows.enumerated() {
            let r = CGRect(x:right,y:352+CGFloat(i)*77+(i==6 ? 26:0),width:596,height:66)
            hits.append((row.0,r))
            let selected=hot(row.0)
            rect(r,selected ? accent:color(0x1b2331,0.93),5)
            label(row.1,right+24,r.midY,25,selected ? black:snow)
            label(row.2,r.maxX-59,r.midY,23,selected ? black:muted,0.2,align:1)
            icon(i==6 ? "checkmark" : "chevron.right",r.maxX-30,r.midY,17,selected ? black:muted)
        }
        label("Select a setting to change it.",right,931,21,muted)
    }

    private func results(_ g:Game,_ width:CGFloat) {
        let left=width/2-586, championship=g.event=="championship"
        let timed = g.qualifying || g.event=="trial"
        let title=g.qualifying ? "QUALIFYING" : timed ? "TIME TRIAL" : championship ? (g.roundIndex==(g.careerEntry == nil ? 3:2) ? "FINAL STANDINGS":"DRIVER STANDINGS"):"RACE CLASSIFICATION"
        logo(left,98)
        label(title,left-3,218,99,snow,-1.2,display:true)
        let stage=championship ? "ROUND \(g.roundIndex+1) / \(g.careerEntry == nil ? 4:3)    •    ":""
        label(stage+circuits[g.circuit].uppercased(),left+1172,100,21,accent,2,align:1)
        let cars = g.race.cars
        func points(_ i:Int)->Int {g.points.indices.contains(i) ? g.points[i] : 0}
        let order=cars.sorted { a,b in
            if championship && points(a.i) != points(b.i) {return points(a.i)>points(b.i)}
            return a.place < b.place
        }
        let local=g.event=="network" ? g.networkIndex:0
        let hero=cars[local]
        func stat(_ key:String,_ value:String,_ y:CGFloat,_ tint:NSColor=snow) {
            label(key,left+2,y,19,muted,1.6)
            label(value,left+470,y,26,tint,0.4,align:1)
            line(CGPoint(x:left,y:y+31),CGPoint(x:left+470,y:y+31),snow.withAlphaComponent(0.16))
        }
        if timed {
            course(g,left+678,322)
            label(g.qualifying ? "STARTING GRID":"FASTEST LAP",left+2,367,21,accent,2.2)
            let result = g.qualifying ? "P\(g.gridSlot)" : time(hero.bestLap)
            label(result,left-4,481,g.qualifying ? 173:117,snow,-1,display:true)
            stat(g.qualifying ? "QUALIFYING TIME":"LAST LAP",time(g.qualifying ? hero.bestLap:hero.lastLap),625)
            stat("PERSONAL BEST",time(g.best),697,accent)
            stat("TYRES",compounds[hero.compound],769)
        } else {
            let two=g.event=="split" && g.players==2
            let rowCount=(order.count+1)/2
            let bestLap=cars.map { $0.bestLap }.filter{$0>0}.min()
            // A local session ends on the last human finish. Do not invent
            // times for unclassified drivers that have not crossed yet.
            let winner=order.first?.finish ?? 0
            func timeOrGap(_ c:Car)->String {
                if c.finish>0 {
                    if c.place==1 || winner<=0 {return time(c.finish)}
                    return String(format:"+%.3f",max(0,c.finish-winner))
                }
                let down=max(0,Int((Double(g.race.laps)*g.track.length-c.d)/g.track.length))
                return down>0 ? (down==1 ? "+1 LAP":"+\(down) LAPS"):"RUNNING"
            }
            let stripe=CGRect(x:left,y:298,width:1172,height:81)
            rect(stripe,color(0x192433,0.95),4)
            func summary(_ car:Car,_ x:CGFloat,_ tint:NSColor) {
                let driver=Grid.entries[Grid.index(car.i,g.selection)]
                rect(CGRect(x:x,y:298,width:6,height:81),tint,2)
                label("P\(car.place)",x+21,337,59,tint,0,display:true,maxWidth:88)
                label(driver.driver.uppercased(),x+128,323,22,snow,0.3,maxWidth:216)
                label(driver.team.uppercased(),x+128,356,16,muted,1.8)
                label("RACE TIME",x+381,323,15,muted,1)
                label(time(car.finish),x+381,355,24,snow)
            }
            summary(hero,left,accent)
            if two {summary(cars[1],left+588,color(0x67eaff))}
            else {
                let standing=(order.firstIndex(where:{$0.i==local}) ?? 0)+1
                let stats=[("BEST LAP",time(hero.bestLap)),("PIT STOPS",String(hero.stops)),
                    (championship ? "STANDING":"PENALTY",championship ? "P\(standing)":hero.penalty>0 ? String(format:"+%.1f s",hero.penalty):"None"),
                    (championship ? "POINTS":"TYRES",championship ? String(points(local)):compounds[hero.compound])]
                for (j,item) in stats.enumerated() {
                    let x=left+590+CGFloat(j)*149
                    label(item.0,x,323,15,muted,1)
                    label(item.1,x,355,24,j==0 ? accent:snow,maxWidth:133)
                }
            }
            for col in 0...1 {
                let x=left+CGFloat(col)*595
                label("POS",x+14,410,15,muted,1)
                label("DRIVER",x+82,410,15,muted,1)
                label(championship ? "FINISH":"BEST LAP",x+406,410,15,muted,1,align:1)
                label(championship ? "POINTS":"TIME / GAP",x+556,410,15,muted,1,align:1)
            }
            for (i,c) in order.enumerated() {
                let x=left+CGFloat(i/rowCount)*595
                let y=450+CGFloat(i%rowCount)*39
                let entry=Grid.entries[Grid.index(c.i,g.selection)]
                let own = c.i==local || (two && c.i==1)
                let tint = own ? black:snow
                let base=own ? (c.i==local ? accent:color(0x67eaff)):color(i%2==0 ? 0x1a2533:0x131d2a,0.96)
                rect(CGRect(x:x,y:y-18.5,width:577,height:37),base,2)
                label(String(format:"%02d",i+1),x+14,y,25,tint,0,display:true)
                slash(x+54,y-10,7,20,color(entry.color),5)
                label(entry.driver,x+82,y,20,tint,0.2,maxWidth:188)
                if own {label(two ? "P\(c.i+1)":"YOU",x+277,y,13,black,0.6)}
                let fastest=bestLap==c.bestLap && !own && !championship
                label(championship ? "P\(c.place)" : time(c.bestLap),x+406,y,18,fastest ? color(0xda8dff):tint,0.2,align:1,maxWidth:94)
                label(championship ? String(points(c.i)) : timeOrGap(c),x+556,y,18,tint,0.2,align:1,maxWidth:141)
            }
        }
        let buttons=finishActions(g), w = (1172-14*CGFloat(buttons.count-1))/CGFloat(buttons.count)
        let captions = ["advance":g.qualifying ? "START RACE":"NEXT ROUND", "restart":g.qualifying ? "RETRY":"RACE AGAIN","replay":"REPLAY","home":"MAIN MENU","career":"DRIVER CAREER"]
        for (i,key) in buttons.enumerated() {
            let r = CGRect(x:left+CGFloat(i)*(w+14),y:903,width:w,height:78)
            hits.append((key,r))
            rect(r,hot(key) ? accent:color(0x1f2735,0.95),5)
            label(captions[key]!,r.midX,r.midY,24,hot(key) ? black:snow,1,align:0.5)
        }
    }

    func updateReplayProgress(_ fraction:Double) {
        guard replayLine.superlayer != nil else {return}
        CATransaction.begin();CATransaction.setDisableActions(true)
        replayLine.bounds.size.width = replayWidth*CGFloat(min(1,max(0,fraction)))
        CATransaction.commit()
    }
    private func replay(_ g:Game,_ width:CGFloat) {
        let x=width/2-514
        rect(CGRect(x:x,y:915,width:1028,height:97),color(0x050a11,0.91),8)
        rect(CGRect(x:x+28,y:953,width:17,height:17),color(0xf9443b),9)
        label("REPLAY",x+63,962,26,snow,1)
        roundButton("replayBack","gobackward.5",x+277,962)
        roundButton("replayPause",g.replayPaused ? "play.fill":"pause.fill",x+358,962)
        roundButton("replayForward","goforward.5",x+439,962)
        let cameraBox=CGRect(x:x+523,y:931,width:263,height:60)
        hits.append(("camera",cameraBox))
        icon("video.fill",cameraBox.minX+31,962,21,hot("camera") ? accent:snow)
        label((cameras+["Broadcast"])[g.camera].uppercased(),cameraBox.minX+64,962,21,hot("camera") ? accent:snow,0.7)
        let exitBox=CGRect(x:x+805,y:931,width:202,height:60)
        hits.append(("back",exitBox))
        label("EXIT",exitBox.minX+60,962,21,hot("back") ? accent:snow,1)
        icon("xmark",exitBox.maxX-42,962,21,hot("back") ? accent:snow)
        rect(CGRect(x:x,y:909,width:1028,height:6),muted.withAlphaComponent(0.65))
        CATransaction.begin();CATransaction.setDisableActions(true)
        if replayLine.superlayer==nil {layer?.addSublayer(replayLine)}
        replayWidth=1028*scale
        replayLine.anchorPoint = .zero
        replayLine.position=CGPoint(x:x*scale,y:offset+909*scale)
        replayLine.bounds=CGRect(x:0,y:0,width:0,height:6*scale)
        replayLine.backgroundColor=accent.cgColor
        updateReplayProgress(g.replayProgress)
        CATransaction.commit()
    }

    private func garage(_ g:Game,_ width:CGFloat) {
        let left = width/2-596, right=left+526
        logo(left,100)
        label("PAUSED",left-4,246,111,snow,-1.3,display:true)
        label(circuits[g.circuit].uppercased(),left,340,22,accent,2)
        let rows=[("pause","Resume","P"),("restart","Restart session","R"),
                  ("controls","Controls",""),("settings","Settings",""),("home","Exit to menu","")]
        for (i,row) in rows.enumerated() {
            let box=CGRect(x:left,y:399+CGFloat(i)*87,width:449,height:74)
            let selected=hot(row.0)
            hits.append((row.0,box))
            rect(box,selected ? accent:color(0x1b2331,0.92),5)
            label(row.1,left+26,box.midY,26,selected ? black:snow)
            label(row.2,box.maxX-63,box.midY,22,selected ? black:muted,0.5,align:1)
            icon("chevron.right",box.maxX-29,box.midY,16,selected ? black:muted)
        }
        for i in 0..<g.players {
            let car=g.race.cars[i]
            let tone=i==0 ? accent:color(0x67eaff)
            let y:CGFloat = g.players==1 ? 334:179+CGFloat(i)*435
            let entry=Grid.entries[Grid.index(car.i,g.selection)]
            let title=entry.code+"    /    "+entry.model
            label(title,right,y,48,snow,0,display:true,maxWidth:309)
            label(compounds[car.compound].uppercased()+"     /     "+String(format:"%.1f KG",car.fuel),right+657,y+4,21,tone,1.4,align:1)
            for (heading,x) in [("TYRE",267),("BRAKE",391),("PRESSURE",528),("WEAR",637)] {
                label(heading,right+CGFloat(x),y+64,16,muted,1,align:1)
            }
            for (j,wheel) in [("Front left",2),("Front right",0),("Rear left",3),("Rear right",1)].enumerated() {
                let tyre=car.tyres[wheel.1]
                let r=CGRect(x:right,y:y+86+CGFloat(j)*50,width:657,height:47)
                rect(r,color(0x18212f,0.88),2)
                let cy=r.midY
                label(wheel.0,right+20,cy,21,snow)
                let heat=tyre.temperature > 115 ? color(0xffb33d):snow
                label(String(format:"%.0f°C",tyre.temperature),right+267,cy,21,heat,align:1)
                label(String(format:"%.0f°C",tyre.brakeTemperature),right+391,cy,21,snow,align:1)
                label(String(format:"%.1f psi",tyre.pressure),right+528,cy,21,snow,align:1)
                let status=tyre.punctured ? "FLAT":"\(Int((100*tyre.wear).rounded()))%"
                label(status,right+637,cy,21,tyre.punctured || tyre.wear>0.7 ? color(0xffb33d):tone,align:1)
            }
            label("DAMAGE",right,y+322,16,muted,1.3)
            for (j,part) in [("Body",car.damage),("Wing",car.wingDamage),("Engine",car.engineDamage)].enumerated() {
                let x=right+124+CGFloat(j)*182
                label(part.0,x,y+322,20,snow)
                label("\(Int((part.1*100).rounded()))%",x+145,y+322,20,part.1>0.3 ? color(0xffb33d):tone,align:1)
            }
        }
    }

    private func modal(_ g: Game,_ width: CGFloat) {
        rect(CGRect(x:-10,y:-1200,width:width+20,height:3480),color(0x050a11,0.86))
        if g.mode=="drivers" {drivers(g,width);return}
        if g.mode=="setupPage" {setupPage(g,width);return}
        if g.mode=="finish" {results(g,width);return}
        if g.mode=="paused" && g.event != "network" {garage(g,width);return}
        let left=width/2-395
        let title = ["paused":g.event=="network" ? "RACE IN PROGRESS":"PAUSED","controls":"CONTROLS","settings":"SETTINGS"][g.mode] ?? ""
        logo(left,113)
        label(title,left-3,253,109,snow,-1.3,display:true)
        var rows = [(String,String,String)]()
        switch g.mode {
        case "settings":
            rows=[("quality","Graphics",profiles[g.quality]),
                  ("response","Steering response",["Progressive","Balanced","Direct"][g.input.response]),("motion","Motion blur",g.motion ? "On":"Off"),
                  ("camera","Camera",cameras[g.camera]),("audio","Audio",g.muted ? "Off":"On"),
                  ("stats","Frame counter",g.telemetry ? "On":"Off"),
                  ("fullscreen","Display",window?.styleMask.contains(.fullScreen)==true ? "Full screen":"Windowed"),("back","Back","Esc")]
        case "paused":
            rows=[("pause","Resume","P"),("home","Leave race","")]
            label("The race continues while this menu is open.",left+3,570,24,muted)
        case "controls":
            let groups=[("DRIVE","PLAYER 1","PLAYER 2","GAMEPAD"),("Throttle","W","↑","RT"),("Brake","S","↓","LT"),("Steer","A   D","←   →","Left stick"),("ERS boost","Left Shift","Right Shift","A / RB"),("Box this lap","B","J","X")]
            for (i,row) in groups.enumerated() {
                let y:CGFloat = 354 + CGFloat(i)*59
                let font:CGFloat = i==0 ? 19:26
                let tint=i==0 ? accent:snow
                label(row.0,left+4,y,font,tint);label(row.1,left+222,y,font,tint)
                label(row.2,left+445,y,font,tint);label(row.3,left+656,y,font,tint)
                line(CGPoint(x:left,y:y+29),CGPoint(x:left+790,y:y+29),snow.withAlphaComponent(0.17))
            }
            label("C   Camera        P   Pause        R   Restart        M   Audio",left+4,727,24,muted)
            label("F   Full screen       H   HUD       T   Frame counter       Esc   Back",left+4,776,24,muted)
            label("Replay     Space   Play / pause      ←   →   Skip 5 seconds",left+4,825,24,muted)
            rows=[("back","Back","Esc")]
        default: break
        }
        let start:CGFloat = g.mode=="controls" ? 884:353
        let pitch:CGFloat = g.mode=="settings" ? 82:86
        for (i,row) in rows.enumerated() {
            let y=start+CGFloat(i)*pitch, selected=hot(row.0)
            let r=CGRect(x:left,y:y,width:790,height:pitch-10)
            hits.append((row.0,r))
            rect(r,selected ? accent:color(0x1b2331,0.92),5)
            label(row.1,left+30,r.midY,28,selected ? black:snow)
            label(row.2,left+730,r.midY,23,selected ? black:muted,0.4,align:1)
            icon("chevron.right",left+760,r.midY,16,selected ? black:muted)
        }
    }
    override func draw(_ dirtyRect:NSRect) {
        guard let game else { return }
        hits.removeAll(keepingCapacity:true)
        scale = min(bounds.height/1080,bounds.width/1400)
        if scale<=0 {return}
        offset = (bounds.height-scale*1080)/2
        let cg = NSGraphicsContext.current!.cgContext
        cg.clear(bounds)
        cg.saveGState()
        cg.translateBy(x:0,y:offset);cg.scaleBy(x:scale,y:scale)
        if game.mode=="home" {home(game,bounds.width/scale)}
        else if game.mode=="replay" {replay(game,bounds.width/scale)}
        else {modal(game,bounds.width/scale)}
        cg.restoreGState()
    }
    func capture(_ path: String) {
        guard let game else{return}
        let output = URL(fileURLWithPath:path+".ui.png")
        let image=NSImage(size:bounds.size,flipped:true) { [self] _ in
            let cg=NSGraphicsContext.current!.cgContext
            if game.players>0 { game.hud.render(in:cg) }
            if !isHidden { draw(bounds) }
            return true
        }
        if let data=image.tiffRepresentation, let rep=NSBitmapImageRep(data:data){
            try? rep.representation(using:.png,properties:[:])?.write(to:output)
        }
    }
}
