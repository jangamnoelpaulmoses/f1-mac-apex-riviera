import AppKit
import ImageIO

/// Photo references are bundled independently from the race geometry. Opening
/// the gallery does not change the active entry or camera in the garage.
final class Photography: NSView {
    private struct Credit: Decodable {
        let title, by, license: String
        let source, terms: URL
    }
    private struct Shot {
        let index:Int
        let file:URL
        let credit:Credit
    }
    private var shots=[Shot]()
    private var cursor=0
    private var picture:NSImage?
    private var fallback=false
    private var hover=""
    private var controls=[(String,CGRect)]()
    private var unit:CGFloat=1, top:CGFloat=0
    private let lime=paint(0xd4ff34), silver=paint(0xafbac8), white=paint(0xf7f9fa), dark=paint(0x080d14)
    override var isFlipped:Bool {true}
    override var isOpaque:Bool {true}
    override var acceptsFirstResponder:Bool {false}
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool {true}

    private static func catalog() -> [Shot] {
        guard let folder=Bundle.main.resourceURL?.appendingPathComponent("Photography") else {return []}
        let decoder=JSONDecoder()
        return Grid.entries.indices.compactMap { i in
            let stem=folder.appendingPathComponent(Grid.entries[i].code)
            let file=stem.appendingPathExtension("jpg")
            guard let data=try? Data(contentsOf:stem.appendingPathExtension("json")),
                  let credit=try? decoder.decode(Credit.self,from:data),
                  let source=CGImageSourceCreateWithURL(file as CFURL,nil),
                  CGImageSourceGetCount(source)>0,
                  CGImageSourceCopyPropertiesAtIndex(source,0,nil) != nil else {return nil}
            return Shot(index:i,file:file,credit:credit)
        }
    }

    func show(_ index:Int,in view:Game) {
        guard superview==nil else {return}
        shots=Self.catalog()
        // Prefer the other car from the same team when an image is unavailable.
        func distance(_ slot:Int)->Int {
            let candidate=shots[slot].index
            return (candidate/2==index/2 ? 0:Grid.count)+abs(candidate-index)
        }
        cursor=shots.indices.min(by:{distance($0)<distance($1)}) ?? 0
        frame=view.bounds
        autoresizingMask=[.width,.height]
        wantsLayer=true
        view.addSubview(self,positioned:.above,relativeTo:nil)
        window?.makeFirstResponder(view)
        loadImage()
        fallback = !shots.isEmpty && shots[cursor].index != index
    }

    private func loadImage() {
        picture=nil
        while !shots.isEmpty {
            cursor %= shots.count
            if let image=NSImage(contentsOf:shots[cursor].file),image.size.width>0,image.size.height>0 {
                picture=image
                let entry=Grid.entries[shots[cursor].index]
                setAccessibilityLabel("\(entry.driver), \(entry.team) \(entry.model). Photo \(cursor+1) of \(shots.count).")
                break
            }
            shots.remove(at:cursor)
        }
        needsDisplay=true
    }

    @discardableResult
    func command(_ action:String)->Bool {
        guard superview != nil else {return false}
        switch action {
        case "back","photo","pause":
            let host=superview
            NSCursor.arrow.set()
            hover=""
            controls.removeAll()
            picture=nil
            removeFromSuperview()
            host?.window?.makeFirstResponder(host)
        case "left","up","right","down","select","space":
            guard shots.count>1 else {return true}
            let step = action=="left" || action=="up" ? -1:1
            cursor=(cursor+shots.count+step)%shots.count
            fallback=false
            loadImage()
        case "fullscreen":
            window?.toggleFullScreen(nil)
        case "source","terms":
            guard shots.indices.contains(cursor) else {return true}
            let credit=shots[cursor].credit
            let link=action=="source" ? credit.source:credit.terms
            if link.scheme=="https",link.host != nil {NSWorkspace.shared.open(link)}
        default:break
        }
        return true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect:bounds,options:[.activeInKeyWindow,.mouseMoved,.mouseEnteredAndExited,.inVisibleRect],owner:self,userInfo:nil))
    }
    private func action(at event:NSEvent)->String {
        let p=convert(event.locationInWindow,from:nil)
        let point=CGPoint(x:p.x/unit,y:(p.y-top)/unit)
        return controls.first(where:{$0.1.contains(point)})?.0 ?? ""
    }
    override func mouseDown(with event:NSEvent) {command(action(at:event))}
    override func mouseMoved(with event:NSEvent) {
        let key=action(at:event)
        guard hover != key else {return}
        hover=key
        (key.isEmpty ? NSCursor.arrow:NSCursor.pointingHand).set()
        needsDisplay=true
    }
    override func mouseExited(with event:NSEvent) {
        hover="";NSCursor.arrow.set();needsDisplay=true
    }

    private func fill(_ rect:CGRect,_ color:NSColor,_ r:CGFloat=0) {
        color.setFill()
        NSBezierPath(roundedRect:rect,xRadius:r,yRadius:r).fill()
    }
    private func text(_ value:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ tint:NSColor,
                      _ limit:CGFloat,_ display:Bool=false,_ kern:CGFloat=0,_ alignment:CGFloat=0) {
        let font=NSFont(name:display ? "BarlowCondensed-ExtraBoldItalic":"Barlow-Bold",size:size) ?? .boldSystemFont(ofSize:size)
        let attrs:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:tint,.kern:kern]
        let width=value.size(withAttributes:attrs).width, fit=min(width,limit)
        let cg=NSGraphicsContext.current!.cgContext
        cg.saveGState()
        cg.translateBy(x:x-fit*alignment,y:y-font.ascender+font.capHeight*0.5)
        cg.scaleBy(x:fit/max(width,1),y:1)
        value.draw(at:.zero,withAttributes:attrs)
        cg.restoreGState()
    }
    private func button(_ key:String,_ title:String,_ x:CGFloat,_ y:CGFloat,_ w:CGFloat) {
        let field=CGRect(x:x,y:y-27,width:w,height:54)
        controls.append((key,field))
        let active=hover==key
        fill(field,active ? lime:paint(0x202a37),5)
        text(title,field.midX,y,19,active ? dark:white,w-22,false,0.5,0.5)
    }

    override func draw(_ dirtyRect:NSRect) {
        controls.removeAll(keepingCapacity:true)
        fill(bounds,dark)
        unit=min(bounds.height/1080,bounds.width/1400)
        guard unit>0 else {return}
        top=(bounds.height-unit*1080)/2
        let width=bounds.width/unit
        let span=min(2290,width-132)
        let left=(width-span)*0.5,right=left+span
        let cg=NSGraphicsContext.current!.cgContext
        cg.saveGState()
        defer {cg.restoreGState()}
        cg.translateBy(x:0,y:top);cg.scaleBy(x:unit,y:unit)
        text("APEX",left,72,53,white,140,true,-0.6)
        fill(CGRect(x:left+112,y:54,width:2,height:36),paint(0x465062))
        text("2026   /   CAR PHOTOGRAPHY",left+141,72,22,lime,538,false,2.4)
        button("back","CLOSE    ESC",right-172,72,172)
        guard let picture,shots.indices.contains(cursor) else {
            text("No photos installed",width/2,520,58,white,980,true,0,0.5)
            text("Press Esc to return to the garage.",width/2,590,23,silver,800,false,0,0.5)
            return
        }
        let shot=shots[cursor],credit=shot.credit,driver=Grid.entries[shot.index]
        let paintColor=paint(driver.color)
        let panel=min(508,max(341,span*0.228))
        let x=right-panel
        let imageArea=CGRect(x:left,y:139,width:x-left-56,height:794)
        let scale=min(imageArea.width/picture.size.width,imageArea.height/picture.size.height)
        let target=CGRect(x:imageArea.midX-picture.size.width*scale/2,y:imageArea.midY-picture.size.height*scale/2,
                          width:picture.size.width*scale,height:picture.size.height*scale)
        fill(target.insetBy(dx:-1,dy:-1),paint(0x344150))
        NSGraphicsContext.current?.imageInterpolation = .high
        picture.draw(in:target,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
        text(String(format:"%02d    /    %02d",cursor+1,shots.count),right-212,72,23,white,190,false,1.7,1)
        fill(CGRect(x:x,y:177,width:panel,height:6),paintColor)
        text(driver.team.uppercased(),x,227,30,white,panel,false,1.8)
        text(driver.model,x-2,315,100,white,panel,true,-1.3)
        text(driver.constructor,x,395,21,silver,panel)
        text(driver.engine+" power unit",x,433,21,silver,panel)
        fill(CGRect(x:x,y:481,width:panel,height:1),paint(0x394555))
        text(String(driver.number),x-2,562,104,paintColor,117,true,-1.6)
        text(driver.code+"   /   "+driver.country,x+132,562,25,white,panel-132,false,1.4)
        text(driver.driver,x,651,39,white,panel)
        let parts=credit.title.components(separatedBy:" - ")
        let clean=(credit.title as NSString).deletingPathExtension
        if parts.count>=4 {
            text(parts[0].uppercased(),x,724,21,lime,panel,false,1.2)
            text((parts.last! as NSString).deletingPathExtension,x,765,23,silver,panel)
        } else {
            text(clean,x,724,21,lime,panel)
        }
        if fallback {text("Showing the closest available entry.",x,814,19,silver,panel)}
        if shots.count>1 {
            let w=(panel-12)*0.5
            button("left","←   PREVIOUS",x,883,w)
            button("right","NEXT   →",x+w+12,883,w)
        }
        fill(CGRect(x:left,y:967,width:span,height:1),paint(0x354253))
        text("Photo by "+credit.by,left,1003,20,white,span-510)
        text(clean,left,1039,18,silver,span-510)
        button("source","SOURCE   ↗",right-379,1019,165)
        button("terms",credit.license+"    ↗",right-200,1019,200)
    }
}

private func paint(_ value:Int)->NSColor {
    NSColor(srgbRed:CGFloat(value>>16&255)/255,green:CGFloat(value>>8&255)/255,
            blue:CGFloat(value&255)/255,alpha:1)
}
