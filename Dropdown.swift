import AppKit

final class Dropdown:NSView {
    private var entries = [NSMenuItem]()
    private var selected = -1
    private var start = 0
    private var selecting = false
    private var openedByHover = false
    private var limit = 1
    private let rowHeight:CGFloat = 24
    private let edge:CGFloat = 4
    private let padding:CGFloat = 8
    private var visibleRows:[(Int,NSRect)] {
        (start..<min(entries.count,start+limit)).map { i in
            (i,NSRect(x:edge,y:edge+CGFloat(i-start)*rowHeight,width:bounds.width-2*edge,height:rowHeight))
        }
    }
    private weak var source:Key?
    override var isFlipped:Bool { true }
    override var isOpaque:Bool { true }

    func present(_ menu:NSMenu, on desk:NSView, x:CGFloat, y:CGFloat, width fixed:CGFloat? = nil, alignRight:Bool = false) {
        dismiss()
        entries = menu.items.filter { !$0.isSeparatorItem }
        selected = -1
        start = 0
        selecting = false
        let widest = entries.map { item in
            (item.title as NSString).size(withAttributes:[.font:menuFont]).width
                + (item.image == nil ? 0 : 23) + (item.keyEquivalent.isEmpty ? 0 : 44)
        }.max() ?? 0
        let width = ceil(fixed ?? min(350,max(194,widest+2*(edge+padding))))
        let fullHeight = 2*edge+CGFloat(entries.count)*rowHeight
        let top = desk.isFlipped ? y : max(2,min(y,desk.bounds.height-fullHeight-2))
        let available = desk.bounds.height-top-2
        limit = fullHeight <= available ? entries.count : max(1,Int((available-2*edge)/rowHeight))
        let menuHeight = min(fullHeight,CGFloat(limit)*rowHeight+2*edge)
        let origin = alignRight ? x-width : x
        frame = NSRect(x:min(origin,desk.bounds.width-width-2),y:desk.isFlipped ? top : desk.bounds.height-top-menuHeight,width:width,height:menuHeight)
        source = (desk as? Desk)?.keys.first { $0.kind == "menu" && $0.frame.minX == x && y == $0.frame.maxY }
        source?.highlight(true)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            context.allowsImplicitAnimation = false
            desk.addSubview(self,positioned:.above,relativeTo:nil)
        }
        needsDisplay = true
    }
    func dismiss() {
        source?.highlight(false)
        source = nil
        openedByHover = false
        entries.removeAll()
        removeFromSuperview()
    }
    private func choose() {
        guard entries.indices.contains(selected) else { return }
        let item = entries[selected]
        guard item.isEnabled, let action = item.action else { return }
        dismiss()
        NSApp.sendAction(action,to:item.target,from:item)
    }
    private func move(_ direction:Int) {
        for _ in entries.indices {
            selected = (max(selected,direction > 0 ? -1 : 0)+direction+entries.count)%entries.count
            if entries[selected].isEnabled { break }
        }
        start = max(0,min(selected,max(start,selected-limit+1)))
        needsDisplay = true
    }
    func handle(_ event:NSEvent, in desk:NSView) -> Bool {
        guard superview != nil else { return false }
        let keys = (desk as? Desk)?.keys ?? []
        switch event.type {
        case .keyDown:
            switch event.keyCode {
            case 53: dismiss()
            case 125: move(1)
            case 126: move(-1)
            case 36,76: choose()
            case 123,124:
                let menus = keys.filter { $0.kind == "menu" }
                if let i = menus.firstIndex(where:{ $0 === source }) {
                    menus[(i+(event.keyCode == 123 ? -1 : 1)+menus.count)%menus.count].performClick(nil)
                }
            default: dismiss(); return false
            }
            return true
        case .rightMouseDown: dismiss(); return false
        case .mouseMoved,.leftMouseDown,.leftMouseDragged,.leftMouseUp,.scrollWheel: break
        default: return false
        }
        let point = desk.convert(event.locationInWindow,from:nil)
        let title = source == nil ? nil : keys.first { $0.kind == "menu" && $0.frame.contains(point) }
        if event.type == .leftMouseUp {
            let shouldChoose = selecting
            selecting = false
            if title != nil || !shouldChoose { return true }
        }
        if !frame.contains(point) {
            if event.type == .leftMouseDown {
                if let title, title === source {
                    if openedByHover { openedByHover = false }
                    else { dismiss() }
                    return true
                }
                dismiss()
                return !desk.subviews.contains { $0 is NSControl && !$0.isHidden && $0.frame.contains(point) }
            }
            if event.type == .leftMouseUp { dismiss(); return true }
            if let title, title !== source, event.type == .mouseMoved || event.type == .leftMouseDragged {
                // A diagonal path to the first command can cross the next title's lower edge.
                if point.y >= title.frame.maxY-8 && point.x >= frame.minX && point.x < frame.maxX { return true }
                title.performClick(nil)
                openedByHover = event.type == .mouseMoved
            }
            if selected != -1 { selected = -1; needsDisplay = true }
            return event.type != .scrollWheel
        }
        if event.type == .leftMouseDown || (event.type == .leftMouseDragged && frame.insetBy(dx:0,dy:4).contains(point)) {
            selecting = true
        }
        if event.type == .scrollWheel {
            start = max(0,min(entries.count-limit,start-Int(event.scrollingDeltaY.rounded(.awayFromZero))))
            needsDisplay = true
        }
        let local = convert(event.locationInWindow,from:nil)
        let index = visibleRows.first { $0.1.contains(local) }?.0 ?? -1
        if selected != index { selected = index; needsDisplay = true }
        if event.type == .leftMouseUp { choose() }
        return true
    }
    private func drawLabel(_ title:String,in frame:NSRect,font:NSFont,color:NSColor,trailing:Bool = false) {
        guard let context = NSGraphicsContext.current?.cgContext, frame.width > 0 else { return }
        let attributes:[NSAttributedString.Key:Any] = [.font:font,.foregroundColor:color]
        var line = CTLineCreateWithAttributedString(NSAttributedString(string:title,attributes:attributes))
        if CTLineGetTypographicBounds(line,nil,nil,nil) > frame.width {
            let dots = CTLineCreateWithAttributedString(NSAttributedString(string:"…",attributes:attributes))
            guard let clipped = CTLineCreateTruncatedLine(line,frame.width,.end,dots) else { return }
            line = clipped
        }
        let ink = CTLineGetImageBounds(line,nil)
        guard !ink.isEmpty else { return }
        let x = trailing ? frame.maxX-ink.maxX : frame.minX-ink.minX
        context.saveGState()
        let scale = window?.backingScaleFactor ?? 1
        context.translateBy(x:ceil(x*scale)/scale,y:((frame.midY+font.capHeight/2)*scale).rounded()/scale)
        context.scaleBy(x:1,y:-1)
        context.textMatrix = .identity
        context.textPosition = .zero
        CTLineDraw(line,context)
        context.restoreGState()
    }

    override func draw(_ rect:NSRect) {
        fill(bounds,rgb(0x42454b))
        fill(bounds.insetBy(dx:1,dy:1),canvas)
        for (i,row) in visibleRows {
            let item = entries[i]
            let active = i == selected && item.isEnabled
            if active {
                rgb(0x3b3b40).setFill()
                NSBezierPath(roundedRect:row,xRadius:4,yRadius:4).fill()
            }
            let colour = !item.isEnabled ? shade : active ? accent : primary
            var content = row.insetBy(dx:padding,dy:0)
            if let image = item.image {
                image.draw(in:NSRect(x:content.minX,y:row.midY-8,width:16,height:16))
                content.origin.x += 23
                content.size.width -= 23
            }
            var title = content
            if !item.keyEquivalent.isEmpty { title.size.width -= 40 }
            drawLabel(item.title,in:title,font:menuFont,color:colour)
            if !item.keyEquivalent.isEmpty {
                let key = item.keyEquivalent
                let hint = (key.lowercased() == key ? "⌘" : "⇧⌘") + key.uppercased()
                drawLabel(hint,in:content,font:.systemFont(ofSize:12),color:active ? white : secondary,trailing:true)
            }
        }
    }
}
