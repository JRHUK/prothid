import AppKit

final class Dropdown:NSView {
    private var entries = [NSMenuItem]()
    private var selected = -1
    private var start = 0
    private var selecting = false
    private var openedByHover = false
    private var limit = 1
    private func height(_ item:NSMenuItem) -> CGFloat { item.isSeparatorItem ? 1 : 25 }
    private var visibleRows:[(Int,NSRect)] {
        var y:CGFloat = 3
        return (start..<min(entries.count,start+limit)).map { i in
            let h = height(entries[i])
            defer { y += h }
            return (i,NSRect(x:1,y:y,width:bounds.width-2,height:h))
        }
    }
    private weak var source:Key?
    override var isFlipped:Bool { true }
    override var isOpaque:Bool { true }

    func present(_ menu:NSMenu, on desk:NSView, x:CGFloat, y:CGFloat, width fixed:CGFloat? = nil) {
        dismiss()
        entries = menu.items
        selected = -1
        start = 0
        selecting = false
        let width = fixed ?? min(350,max(210,CGFloat(entries.map { ($0.title as NSString).size(withAttributes:[.font:uiFont()]).width }.max() ?? 0)+70))
        let fullHeight = entries.reduce(CGFloat(6)) { $0 + height($1) }
        let top = desk.isFlipped ? y : max(2,min(y,desk.bounds.height-fullHeight-2))
        let available = desk.bounds.height-top-2
        limit = fullHeight <= available ? entries.count : max(1,Int((available-6)/25))
        let menuHeight = min(fullHeight,CGFloat(limit*25+6))
        frame = NSRect(x:min(x,desk.bounds.width-width-2),y:desk.isFlipped ? top : desk.bounds.height-top-menuHeight,width:ceil(width),height:menuHeight)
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
        guard item.isEnabled, !item.isSeparatorItem, let action = item.action else { return }
        dismiss()
        NSApp.sendAction(action,to:item.target,from:item)
    }
    private func move(_ direction:Int) {
        for _ in entries.indices {
            selected = (max(selected,direction > 0 ? -1 : 0)+direction+entries.count)%entries.count
            if !entries[selected].isSeparatorItem && entries[selected].isEnabled { break }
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
    override func draw(_ rect:NSRect) {
        fill(bounds,rgb(0x42454b))
        fill(bounds.insetBy(dx:1,dy:1),canvas)
        for (i,row) in visibleRows {
            let item = entries[i]
            if item.isSeparatorItem {
                fill(row,divider)
                continue
            }
            let active = i == selected && item.isEnabled
            if active { fill(row,rgb(0x34363b)) }
            let colour = !item.isEnabled ? shade : active ? accent : primary
            item.image?.draw(in:NSRect(x:8,y:row.minY+4,width:16,height:16))
            let x:CGFloat = item.image == nil ? 12 : 32
            label(item.title,NSRect(x:x,y:row.minY,width:row.width-x-(item.keyEquivalent.isEmpty ? 4 : 40),height:25),colour)
            if !item.keyEquivalent.isEmpty {
                let key = item.keyEquivalent
                let hint = (key.lowercased() == key ? "⌘" : "⇧⌘") + key.uppercased()
                label(hint,NSRect(x:row.maxX-39,y:row.minY,width:36,height:25),active ? white : shade,uiFont(12),center:true)
            }
        }
    }
}
