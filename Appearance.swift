import AppKit

private final class Choice:NSPopUpButton {
    var showPalette = false
    override func mouseDown(with event:NSEvent) { performClick(nil) }
    override func performClick(_ sender:Any?) {
        guard let panel = window as? SquarePanel,let view = panel.contentView else { return }
        let options = NSMenu()
        for (index,name) in itemTitles.enumerated() {
            let item = options.addItem(withTitle:name,action:#selector(selectChoice(_:)),keyEquivalent:"")
            if showPalette {
                let swatch = palette(index).map(rgb)
                item.image = NSImage(size:NSSize(width:16,height:16),flipped:true) { rect in
                    fill(rect,shade)
                    fill(rect.insetBy(dx:1,dy:1),swatch[0])
                    for i in 1...3 {
                        fill(NSRect(x:3,y:i*4,width:i == 2 ? 7 : 10,height:2),swatch[i])
                    }
                    return true
                }
            }
            item.target = self
            item.tag = index
        }
        panel.dropdown.present(options,on:view,x:frame.minX,y:view.bounds.height-frame.minY,width:frame.width)
    }
    @objc private func selectChoice(_ item:NSMenuItem) {
        selectItem(at:item.tag)
        sendAction(action,to:target)
    }
    override func draw(_ rect:NSRect) {
        fill(bounds,shade)
        fill(bounds.insetBy(dx:1,dy:1),selectionFill)
        label(titleOfSelectedItem ?? "",NSRect(x:7,y:0,width:bounds.width-29,height:bounds.height))
        let arrow = NSRect(x:bounds.width-22,y:1,width:21,height:bounds.height-2)
        fill(arrow,isHighlighted ? shade : divider)
        label("▾",arrow,white,uiFont(15),center:true)
    }
}

final class SquareButton:NSButton {
    func fit(atRight edge:CGFloat, bottom:CGFloat = 20) {
        let width = ceil((title as NSString).size(withAttributes:[.font:uiFont(13,primary)]).width)+28
        frame = NSRect(x:edge-width,y:bottom,width:width,height:30)
    }
    var checkbox = false
    var primary = false
    override func draw(_ rect:NSRect) {
        if title == "×" {
            fill(bounds,isHighlighted ? selectionFill : divider)
            let image = NSImage(systemSymbolName:"xmark",accessibilityDescription:nil)?.withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize:11,weight:.semibold).applying(.init(paletteColors:[white])))
            image?.draw(in:NSRect(x:11,y:11,width:12,height:12))
        } else if primary {
            fill(bounds,isHighlighted ? rgb(0xc5c5ca) : accent)
            label(title,bounds,canvas,uiFont(13,true),center:true)
        } else if !checkbox {
            fill(bounds,shade)
            fill(bounds.insetBy(dx:1,dy:1),isHighlighted ? divider : selectionFill)
            label(title,bounds,white,uiFont(),center:true)
        } else {
            let box = NSRect(x:1,y:4,width:15,height:15)
            fill(box,shade)
            fill(box.insetBy(dx:1,dy:1),selectionFill)
            if state == .on { label("✓",box,accent,uiFont(14,true),center:true) }
            label(title,NSRect(x:22,y:0,width:bounds.width-22,height:bounds.height))
        }
    }
}

private final class Swatch:NSColorWell {
    override func mouseDown(with event:NSEvent) {
        guard let panel = window as? SquarePanel,let view = panel.contentView else { return }
        let menu = NSMenu()
        for (i,title) in (inkNames + ["Custom hex…"]).enumerated() {
            let item = menu.addItem(withTitle:title,action:#selector(pick(_:)),keyEquivalent:"")
            item.target = self
            item.tag = i
            if inks.indices.contains(i) { item.image = colourChip(i) }
        }
        panel.dropdown.present(menu,on:view,x:frame.maxX+3,y:36,width:146)
    }
    @objc private func pick(_ item:NSMenuItem) {
        if inks.indices.contains(item.tag) { color = inks[item.tag] }
        else {
            let initial = String(format:"#%06X",palette(theme)[tag])
            let dialog = PromptPanel("Custom colour",action:"Apply",rows:[("Hex colour",initial)])
            func hex(_ value:String) -> Int? {
                let text = value.hasPrefix("#") ? value.dropFirst() : value[...]
                return text.count == 6 && text.allSatisfy(\.isHexDigit) ? Int(text,radix:16) : nil
            }
            guard let result = dialog.run(over:window,check:{ hex($0[0]) == nil ? "Enter six hexadecimal digits, for example #009300." : nil }),
                  let value = hex(result[0]) else { return }
            color = rgb(value)
        }
        sendAction(action,to:target)
    }
    override func draw(_ rect:NSRect) {
        fill(bounds,isActive ? inks[12] : shade)
        fill(bounds.insetBy(dx:1,dy:1),selectionFill)
        fill(bounds.insetBy(dx:3,dy:3),color)
    }
}

private final class PanelSurface:NSView {
    override func draw(_ rect:NSRect) {
        fill(bounds,rgb(0x414348))
        fill(bounds.insetBy(dx:1,dy:1),canvas)
        let bar = NSRect(x:0,y:bounds.height-34,width:bounds.width,height:34)
        fill(bar,divider)
        let title = NSAttributedString(string:window?.title ?? "",attributes:[.font:uiFont(14,true),.foregroundColor:white])
        let line = CTLineCreateWithAttributedString(title)
        let ink = CTLineGetImageBounds(line,nil)
        if let context = NSGraphicsContext.current?.cgContext {
            context.saveGState()
            context.textMatrix = .identity
            context.textPosition = CGPoint(x:20,y:bar.midY-ink.midY)
            CTLineDraw(line,context)
            context.restoreGState()
        }
    }
    override func mouseDown(with event:NSEvent) {
        if convert(event.locationInWindow,from:nil).y >= bounds.height-34 { window?.performDrag(with:event) }
    }
}

class SquarePanel:NSPanel {
    override var canBecomeKey:Bool { true }
    let dropdown = Dropdown()
    init(_ heading:String,width:CGFloat,height:CGFloat) {
        super.init(contentRect:NSRect(x:0,y:0,width:width,height:height),styleMask:.borderless,backing:.buffered,defer:false)
        title = heading
        isReleasedWhenClosed = false
        animationBehavior = .none
        appearance = NSAppearance(named:.darkAqua)
        acceptsMouseMovedEvents = true
        contentView = PanelSurface(frame:NSRect(x:0,y:0,width:width,height:height))
        let close = SquareButton(title:"×",target:self,action:#selector(cancelOperation(_:)))
        close.frame = NSRect(x:width-34,y:height-34,width:34,height:34)
        close.setAccessibilityLabel("Close " + heading)
        contentView?.addSubview(close)
    }
    override func sendEvent(_ event:NSEvent) {
        if let view = contentView, dropdown.handle(event,in:view) { return }
        super.sendEvent(event)
    }
    override func resignKey() { dropdown.dismiss(); super.resignKey() }
    override func cancelOperation(_ sender:Any?) { close() }
    override func close() { dropdown.dismiss(); super.close() }
    func place(over window:NSWindow?) {
        guard let parent = window,let screen = parent.screen else { center(); return }
        let rect = NSRect(x:floor(parent.frame.midX-frame.width/2),y:floor(parent.frame.midY-frame.height/2),width:frame.width,height:frame.height)
        let visible = screen.visibleFrame
        setFrameOrigin(NSPoint(x:max(visible.minX,min(visible.maxX-frame.width,rect.minX)),y:max(visible.minY,min(visible.maxY-frame.height,rect.minY))))
    }
}

class PromptPanel:SquarePanel {
    private(set) var fields = [NSTextField]()
    let tls = SquareButton(checkboxWithTitle:"Use TLS encryption",target:nil,action:nil)
    fileprivate let feedback = NSTextField(labelWithString:"")
    private var validate:([String])->String? = { _ in nil }
    private let primary:SquareButton
    init(_ heading:String, action:String, rows:[(String,String)], connection:Bool = false) {
        primary = SquareButton(title:action,target:nil,action:nil)
        let h = 114+rows.count*38+(connection ? 109 : 0)
        super.init(heading,width:440,height:CGFloat(h))
        let view = contentView!
        for (i,row) in rows.enumerated() {
            let y = h-82-i*38-(connection ? 38 : 0)
            let name = NSTextField(labelWithString:row.0)
            name.font = uiFont()
            name.frame = NSRect(x:18,y:y+3,width:100,height:20)
            view.addSubview(name)
            let border = NSView(frame:NSRect(x:120,y:y,width:300,height:28))
            border.wantsLayer = true
            border.layer?.backgroundColor = selectionFill.cgColor
            border.layer?.borderWidth = 1
            border.layer?.borderColor = shade.cgColor
            view.addSubview(border)
            let field = NSTextField(string:row.1)
            field.isBordered = false
            field.backgroundColor = selectionFill
            field.textColor = white
            field.focusRingType = .none
            field.font = uiFont(14)
            field.frame = NSRect(x:127,y:y+4,width:286,height:19)
            field.setAccessibilityLabel(row.0)
            field.target = self
            field.action = #selector(accept)
            field.cell?.usesSingleLineMode = true
            if row.0 == "Channel" { field.placeholderString = connection ? "#channel (optional)" : "#channel" }
            view.addSubview(field)
            fields.append(field)
        }
        if connection {
            tls.checkbox = true
            tls.state = .on
            tls.frame = NSRect(x:119,y:98,width:300,height:23)
            view.addSubview(tls)
            feedback.stringValue = "Save adds this server to Quick Connect."
        }
        feedback.frame = NSRect(x:118,y:58,width:304,height:34)
        feedback.isHidden = !connection
        feedback.font = uiFont(12)
        feedback.textColor = secondary
        feedback.maximumNumberOfLines = 2
        feedback.lineBreakMode = .byWordWrapping
        view.addSubview(feedback)
        let cancel = SquareButton(title:connection ? "Close" : "Cancel",target:self,action:#selector(cancelOperation(_:)))
        primary.target = self
        primary.action = #selector(accept)
        primary.primary = true
        primary.keyEquivalent = "\r"
        cancel.keyEquivalent = "\u{1b}"
        primary.fit(atRight:420)
        cancel.fit(atRight:primary.frame.minX-8)
        view.addSubview(cancel)
        view.addSubview(primary)
        initialFirstResponder = fields.first
    }
    fileprivate var values:[String] { fields.map { $0.stringValue.trimmingCharacters(in:.whitespacesAndNewlines) } }
    func run(over parent:NSWindow?,check:@escaping ([String])->String?) -> [String]? {
        validate = check
        place(over:parent)
        defer { orderOut(nil) }
        return NSApp.runModal(for:self) == .OK ? values : nil
    }
    override func cancelOperation(_ sender:Any?) { NSApp.stopModal(withCode:.cancel) }
    @objc private func accept() {
        if let message = validate(values) {
            if feedback.isHidden, let view = contentView {
                let original = view.subviews.map { ($0,$0.frame.origin) }
                setFrame(frame.insetBy(dx:0,dy:-16),display:false)
                for (control,point) in original where point.y >= 70 && control !== feedback {
                    control.setFrameOrigin(NSPoint(x:point.x,y:point.y+32))
                }
                feedback.isHidden = false
            }
            feedback.textColor = danger
            feedback.stringValue = message
        } else { NSApp.stopModal(withCode:.OK) }
    }
}

struct ServerProfile:Codable,Equatable {
    let host:String
    let port:UInt16
    let nick:String
    let channel:String
    let tls:Bool
    let name:String
    var title:String {
        let address = host.contains(":") ? "[\(host)]" : host
        return (name.isEmpty ? "\(address):\(port)" : name) + " · " + nick + (channel.isEmpty ? "" : " · " + channel)
    }
    var fields:[String] { [host,String(port),nick,channel,name] }
    static func error(_ v:[String]) -> String? {
        guard v.count == 5, IRC.valid(v[0]), IRC.endpoint(v[0]) != nil else { return "Enter a server hostname or IP address." }
        guard let port = UInt16(v[1]),port > 0 else { return "Enter a port between 1 and 65535." }
        guard IRC.valid(v[2]) else { return "Enter a nickname without spaces." }
        guard v[3].isEmpty || (IRC.valid(v[3]) && Room(v[3]).channel) else { return "Start the channel with # or leave it blank." }
        guard v[4].count <= 48 && !v[4].contains(where:{ $0.isNewline }) else { return "Use a name up to 48 characters long." }
        return nil
    }
    static var saved:[ServerProfile] {
        guard let data = preferences.data(forKey:"quickConnectServers"),
              let items = try? PropertyListDecoder().decode([ServerProfile].self,from:data) else { return [] }
        return items.filter { error($0.fields) == nil }
    }
}

final class ConnectionPanel:PromptPanel {
    private let picker = Choice()
    private let remove = SquareButton(title:"Remove",target:nil,action:nil)
    private let save = SquareButton(title:"Save",target:nil,action:nil)
    private var profiles = ServerProfile.saved
    private let initial:ServerProfile
    init(initial:ServerProfile) {
        self.initial = initial
        let rows = Array(zip(["Server","Port","Nickname","Channel","Label"],initial.fields))
        super.init("Quick Connect",action:"Connect",rows:rows,connection:true)
        let view = contentView!
        fields[4].placeholderString = "Display name (optional)"
        let caption = NSTextField(labelWithString:"Saved")
        caption.font = uiFont()
        caption.frame = NSRect(x:18,y:view.bounds.height-79,width:100,height:20)
        view.addSubview(caption)
        picker.frame = NSRect(x:120,y:view.bounds.height-82,width:300,height:28)
        picker.bezelStyle = .regularSquare
        picker.setAccessibilityLabel("Saved servers")
        picker.target = self
        picker.action = #selector(loadProfile)
        view.addSubview(picker)
        save.target = self
        save.action = #selector(saveProfile)
        remove.target = self
        remove.action = #selector(removeProfile)
        view.addSubview(save)
        view.addSubview(remove)
        reload(0)
    }
    private func reload(_ index:Int) {
        picker.removeAllItems()
        picker.addItem(withTitle:"New server")
        for profile in profiles { picker.menu?.addItem(withTitle:profile.title,action:nil,keyEquivalent:"") }
        picker.selectItem(at:index)
        loadProfile()
    }
    @objc private func loadProfile() {
        let index = picker.indexOfSelectedItem-1
        let profile = profiles.indices.contains(index) ? profiles[index] : initial
        for (field,value) in zip(fields,profile.fields) { field.stringValue = value }
        tls.state = profile.tls ? .on : .off
        save.title = index < 0 ? "Save" : "Update"
        save.fit(atRight:0)
        save.setFrameOrigin(NSPoint(x:20,y:20))
        remove.fit(atRight:0)
        remove.setFrameOrigin(NSPoint(x:save.frame.maxX+8,y:20))
        remove.isHidden = index < 0
        feedback.textColor = secondary
        feedback.stringValue = index < 0 ? "Save adds this server to Quick Connect." : "Update saves changes on this Mac."
    }
    var profile:ServerProfile? {
        let v = values
        guard ServerProfile.error(v) == nil,let port = UInt16(v[1]) else { return nil }
        return ServerProfile(host:v[0],port:port,nick:v[2],channel:v[3],tls:tls.state == .on,name:v[4])
    }
    private func commit(_ items:[ServerProfile],_ index:Int,_ message:String) {
        guard let data = try? PropertyListEncoder().encode(items) else {
            feedback.textColor = danger
            feedback.stringValue = "Could not save these settings."
            return
        }
        preferences.set(data,forKey:"quickConnectServers")
        profiles = items
        reload(index)
        feedback.stringValue = message
    }
    @objc private func saveProfile() {
        guard let profile else {
            feedback.textColor = danger
            feedback.stringValue = ServerProfile.error(values) ?? "Check the server settings."
            return
        }
        let index = picker.indexOfSelectedItem-1
        if profiles.enumerated().contains(where:{ $0.offset != index && $0.element.title.lowercased() == profile.title.lowercased() }) {
            feedback.textColor = danger
            feedback.stringValue = "Already saved. Choose a different name."
            return
        }
        var items = profiles
        if index < 0 { items.append(profile) } else { items[index] = profile }
        commit(items,index < 0 ? items.count : index+1,"Saved to Quick Connect.")
    }
    @objc private func removeProfile() {
        let index = picker.indexOfSelectedItem-1
        guard profiles.indices.contains(index) else { return }
        var items = profiles
        items.remove(at:index)
        commit(items,0,"Removed from Quick Connect.")
    }
}

final class AppearancePanel: SquarePanel {
    private weak var desk:Desk?
    private let presets = Choice()
    private let times = SquareButton(checkboxWithTitle:"Timestamps",target:nil,action:nil)
    private var wells = [NSColorWell]()
    private let preview = ChatText()
    init(_ desk:Desk) {
        self.desk = desk
        super.init("Prothid Appearance",width:480,height:410)
        hidesOnDeactivate = false
        let view = contentView!
        func caption(_ name:String,_ x:Int,_ y:Int,_ width:Int) {
            let field = NSTextField(labelWithString:name)
            field.font = uiFont(12)
            field.frame = NSRect(x:x-2,y:y,width:width+2,height:20)
            view.addSubview(field)
        }
        func picker(_ control:NSPopUpButton,_ name:String,_ values:[String],_ x:Int,_ y:Int,_ width:Int) {
            caption(name,x,y+28,width)
            control.frame = NSRect(x:x,y:y,width:width,height:26)
            control.bezelStyle = .regularSquare
            control.addItems(withTitles:values)
            control.setAccessibilityLabel(name)
            control.target = self
            control.action = #selector(apply(_:))
            view.addSubview(control)
        }
        presets.showPalette = true
        picker(presets,"Theme",themes,20,311,224)
        times.checkbox = true
        times.frame = NSRect(x:264,y:312,width:196,height:23)
        times.target = self
        times.action = #selector(apply(_:))
        view.addSubview(times)
        for (i,name) in ["Background","Messages","Events","Actions","My nick","Time","User list"].enumerated() {
            let x = [20,144,256,358][i%4], y = 266-(i/4)*36
            let well = Swatch(frame:NSRect(x:x,y:y,width:28,height:25))
            well.isBordered = false
            well.tag = i
            well.target = self
            well.action = #selector(apply(_:))
            well.setAccessibilityLabel(name)
            view.addSubview(well)
            wells.append(well)
            caption(name,x+38,y+1,82)
        }
        preview.isVerticallyResizable = false
        preview.isHorizontallyResizable = false
        preview.frame = NSRect(x:20,y:70,width:440,height:140)
        preview.textContainerInset = NSSize(width:10,height:10)
        preview.textContainer?.lineFragmentPadding = 0
        preview.wantsLayer = true
        preview.layer?.borderColor = divider.cgColor
        preview.layer?.borderWidth = 1
        preview.isEditable = false
        preview.isSelectable = false
        preview.textContainer?.widthTracksTextView = true
        view.addSubview(preview)
        for (name,action) in [("Reset Theme",#selector(resetTheme)),("Desktop icon…",#selector(showIcons)),("Done",#selector(done))] {
            let button = SquareButton(title:name,target:self,action:action)
            button.fit(atRight:460)
            if name == "Reset Theme" { button.setFrameOrigin(NSPoint(x:20,y:20)) }
            if name == "Desktop icon…" { button.setFrameOrigin(NSPoint(x:148,y:20)) }
            button.bezelStyle = .regularSquare
            if name == "Done" { button.keyEquivalent = "\r" }
            view.addSubview(button)
        }
        place(over:desk.window)
    }
    func sync() {
        presets.selectItem(at:theme)
        times.state = desk?.stamps == true ? .on : .off
        for well in wells { well.color = colours[well.tag] }
        preview.backgroundColor = paper
        let sample = NSMutableAttributedString()
        for (text,index) in [("* Joined #afterhours",3),("<pixel> hello!",1),("* nova waves",6),("<guest> hey!",1)] {
            if sample.length > 0 { sample.append(NSAttributedString(string:"\n")) }
            sample.append(messageRow(Line(time:"21:04:00",body:text,color:index,ownMessage:text.hasPrefix("<guest>")),stamps:times.state == .on))
        }
        preview.textStorage?.setAttributedString(sample)
        preview.needsDisplay = true
    }
    @objc private func apply(_ sender:NSControl) {
        if let well = sender as? NSColorWell, let c = well.color.usingColorSpace(.sRGB) {
            var values = palette(theme)
            values[well.tag] = [c.redComponent,c.greenComponent,c.blueComponent].reduce(0) { ($0 << 8) | Int(($1*255).rounded()) }
            preferences.set(values,forKey:"colours.\(theme)")
        }
        desk?.stamps = times.state == .on
        desk?.restyle(presets.indexOfSelectedItem)
    }
    @objc private func showIcons() { IconPanel().run(over:self) }
    @objc private func resetTheme() {
        preferences.removeObject(forKey:"colours.\(theme)")
        desk?.restyle(theme)
    }
    @objc private func done() { close() }
    override func close() {
        parent?.removeChildWindow(self)
        wells.forEach { $0.deactivate() }
        super.close()
        desk?.focus()
    }
}
