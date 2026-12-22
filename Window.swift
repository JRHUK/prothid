import AppKit

final class Key:NSButton {
    var kind = "", caption = "", icon = ""
    var actionBlock:()->Void = {}
    override var isFlipped:Bool { true }
    override var acceptsFirstResponder:Bool { false }
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func mouseDown(with event:NSEvent) { performClick(nil) }
    override func performClick(_ sender:Any?) { if isEnabled { actionBlock() } }
    @objc func runAction() { performClick(nil) }
    override func draw(_ rect:NSRect) {
        if isHighlighted { fill(bounds,rgb(0x2c2a2e)) }
        if kind == "menu" {
            label(caption,bounds.offsetBy(dx:0,dy:-1),isHighlighted ? accent : primary,interfaceFont,center:true)
            return
        }
        if icon == "logo" { lightning(6,6); return }
        let color = kind == "quiet" ? secondary : accent
        let size:CGFloat = icon == "person.3.fill" ? 10 : 14
        let config = NSImage.SymbolConfiguration(pointSize:size,weight:.semibold).applying(.init(paletteColors:[color]))
        if let image = NSImage(systemSymbolName:icon,accessibilityDescription:nil)?.withSymbolConfiguration(config) {
            image.draw(in:NSRect(x:floor(bounds.midX-image.size.width/2),y:floor(bounds.midY-image.size.height/2),width:image.size.width,height:image.size.height),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
        }
    }
}

final class RoomTree: NSView {
    weak var desk:Desk?
    var collapsed = Set<String>()
    private var rows = [(String,Int,Room?)]()
    private let rowHeight:CGFloat = 25
    private let indent:CGFloat = 17
    private let rootX:CGFloat = 14
    private var lastBranch = 0
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override var isFlipped:Bool { true }
    func reload() {
        guard let d = desk else { return }
        let c = d.client
        rows = [(c.host.uppercased(),0,c.status)]
        if !collapsed.contains("network") {
            for channel in [true,false] {
                let rooms = c.rooms.dropFirst().filter { $0 !== c.directory && $0.channel == channel }
                if rooms.isEmpty { continue }
                let folder = channel ? "Channels" : "Queries"
                rows.append(("\(folder) (\(rooms.count))",1,nil))
                if !collapsed.contains(folder) {
                    for r in rooms { rows.append((r.name,2,r)) }
                }
            }
        }
        if !collapsed.contains("network"), c.rooms.contains(where:{ $0 === c.directory }) {
            rows.append((c.directory.name,1,c.directory))
        }
        lastBranch = rows.lastIndex { $0.1 == 1 } ?? 0
        frame.size = NSSize(width:d.tree.contentSize.width,height:max(d.tree.contentSize.height,CGFloat(rows.count)*rowHeight+6))
        needsDisplay = true
    }
    override func draw(_ rect:NSRect) {
        fill(rect,canvas)
        if let current = desk?.client.current,let index = rows.firstIndex(where:{ $0.2 === current }) {
            let y = CGFloat(index)*rowHeight+3
            fill(NSRect(x:0,y:y,width:bounds.width,height:rowHeight),selectionFill)
            fill(NSRect(x:0,y:y,width:2,height:rowHeight),accent)
        }
        let lines = NSBezierPath()
        lines.lineWidth = 1
        lines.setLineDash([1,2],count:2,phase:0)
        func branch(_ x:CGFloat,_ y:CGFloat,_ endX:CGFloat,_ endY:CGFloat) {
            lines.move(to:NSPoint(x:x+0.5,y:y+0.5))
            lines.line(to:NSPoint(x:endX+0.5,y:endY+0.5))
        }
        let mid = 3 + floor(rowHeight/2)
        if lastBranch > 0 { branch(rootX+indent,mid+8,rootX+indent,mid+CGFloat(lastBranch)*rowHeight) }
        for (i,(_,depth,_)) in rows.enumerated() {
            let y = mid + CGFloat(i)*rowHeight
            let x = rootX + CGFloat(depth)*indent
            if depth > 0 { branch(x,y,x+9,y) }
            if depth == 2 { branch(x,y-rowHeight+(rows[i-1].1 == 1 ? 8 : 0),x,y) }
        }
        rgb(0x57535d).setStroke()
        lines.stroke()
        for (i,(title,depth,room)) in rows.enumerated() {
            let y = CGFloat(i)*rowHeight+3
            if y+rowHeight < rect.minY || y > rect.maxY { continue }
            let x = rootX + CGFloat(depth)*indent
            let cy = y+floor(rowHeight/2)
            if depth == 0 || room == nil {
                let key = depth == 0 ? "network" : String(title.prefix { $0 != " " })
                let box = NSRect(x:x-5,y:cy-5,width:11,height:11)
                fill(box,secondary)
                fill(box.insetBy(dx:1,dy:1),canvas)
                fill(NSRect(x:x-3,y:cy,width:7,height:1),accent)
                if collapsed.contains(key) { fill(NSRect(x:x,y:cy-3,width:1,height:7),accent) }
            }
            if depth == 0 {
                let c = desk?.client
                (c?.online == true || c?.demo == true ? positive : c?.state == "Offline" ? danger : warning).setFill()
                NSBezierPath(ovalIn:NSRect(x:x+14,y:cy-3,width:7,height:7)).fill()
            }
            let start = x + (depth == 0 ? 28 : 12)
            let count = room?.unreadCount ?? 0
            let badge = count > 0 ? String(count) : ""
            let size = ceil((badge as NSString).size(withAttributes:[.font:interfaceFont]).width)
            let tint = room?.mentioned == true ? warning : count > 0 ? accent : primary
            label(title,NSRect(x:start,y:y,width:max(0,bounds.width-start-size-16),height:rowHeight),tint,interfaceFont)
            if count > 0 { label(badge,NSRect(x:bounds.width-size-12,y:y,width:size+2,height:rowHeight),tint,interfaceFont) }
        }
    }
    override func mouseDown(with event:NSEvent) {
        let p = convert(event.locationInWindow,from:nil)
        let i = Int(floor((p.y-3)/rowHeight))
        guard rows.indices.contains(i),let d = desk else { return }
        let (title,depth,room) = rows[i]
        if let room, depth != 0 || p.x > rootX+8 { d.show(room) }
        else {
            let key = depth == 0 ? "network" : String(title.prefix { $0 != " " })
            if !collapsed.insert(key).inserted { collapsed.remove(key) }
            reload()
        }
    }
}

final class Desk: NSView, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    let client = IRC()
    let directoryScroll = NSScrollView()
    let directoryTable = NSTableView()
    private var directoryRows = [ChannelEntry]()
    private var directoryVersion = -1
    private var browsing:Bool { client.current === client.directory }

    func openList() {
        client.requestList()
        refresh()
        updateLayout()
        focus()
    }
    private func filterChannels() {
        let query = input.stringValue
        directoryRows = query.isEmpty || query.hasPrefix("/") ? client.channels : client.channels.filter {
            $0.name.localizedCaseInsensitiveContains(query) || $0.topic.localizedCaseInsensitiveContains(query)
        }
        directoryTable.deselectAll(nil)
        directoryTable.reloadData()
    }
    func controlTextDidChange(_ notification:Notification) {
        if browsing { filterChannels() }
    }
    @objc func joinListed() {
        let row = directoryTable.clickedRow
        guard directoryRows.indices.contains(row) else { return }
        client.input("/join " + directoryRows[row].name)
        refresh()
        focus()
    }

    let dropdown = Dropdown()
    private static func newTranscript() -> ChatText {
        let transcript = ChatText()
        transcript.isEditable = false
        transcript.isSelectable = true
        transcript.isRichText = true
        transcript.textContainerInset = NSSize(width:12,height:12)
        transcript.textContainer?.lineFragmentPadding = 0
        transcript.usesFindBar = true
        transcript.linkTextAttributes = [.underlineStyle:1]
        transcript.drawsBackground = false
        transcript.autoresizingMask = [.width]
        transcript.isVerticallyResizable = true
        transcript.isHorizontallyResizable = false
        transcript.textContainer?.widthTracksTextView = true
        transcript.maxSize = NSSize(width:1e6,height:1e8)
        return transcript
    }
    private(set) var transcript = Desk.newTranscript()
    private var recent = [(room:Room,view:ChatText,count:Int,generation:Int)]()
    let scroll = NSScrollView(), people = NSScrollView()
    let list = NSTableView()
    let input = ChatField()
    var names = [String]()
    var stamps = preferences.bool(forKey:"inlineTimestamps")
    var keys = [Key]()

    var history = [String](), cursor = 0, draft = ""
    var drawn: Room?, count = 0, generation = -1
    private var rosterVersion = -1
    private struct Chrome: Equatable {
        let tabs: [String]
        let room: ObjectIdentifier
        let nick, host, state, topic: String
        let users: Int
        let stamps: Bool
    }
    private var chrome: Chrome?
    var scheduled = false
    weak var composing: Room?
    let tree = NSScrollView(), branches = RoomTree()

    var settings:AppearancePanel?
    var treeVisible = true
    var membersVisible = true
    var left:CGFloat { treeVisible ? min(220,max(184,floor(bounds.width*0.24))) : 0 }
    var usersWidth:CGFloat { client.current.channel && membersVisible && bounds.width >= 820 ? min(180,floor(bounds.width*0.19)) : 0 }
    var entryHeight:CGFloat { 37 }
    var promptText:String { browsing ? "filter >" : client.nick+" >" }
    func updateLayout() {
        needsLayout = true
        layoutSubtreeIfNeeded()
        needsDisplay = true
    }
    func show(_ room:Room) {
        if room !== client.current { client.select(room); refresh() }
        focus()
    }
    func zoomPane() {
        treeVisible.toggle()
        membersVisible = treeVisible
        updateLayout()
    }
    func toggleTree() { treeVisible.toggle(); updateLayout() }
    override var isFlipped: Bool { true }
    override init(frame: NSRect) {
        super.init(frame:frame)
        appearance = NSAppearance(named:.darkAqua)
        loadTypography()
        branches.desk = self
        tree.documentView = branches
        tree.backgroundColor = canvas
        tree.scrollerStyle = .overlay
        tree.hasVerticalScroller = true
        tree.autohidesScrollers = true
        addSubview(tree)
        directoryTable.style = .plain
        directoryTable.intercellSpacing = .zero
        directoryTable.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        directoryTable.allowsColumnReordering = false
        for (title,width) in [("Channel",210),("Users",76),("Topic",520)] {
            let column = NSTableColumn(identifier:.init(title))
            column.title = title
            column.minWidth = title == "Topic" ? 220 : 60
            column.width = CGFloat(width)
            directoryTable.addTableColumn(column)
        }
        directoryTable.delegate = self
        directoryTable.dataSource = self
        directoryTable.target = self
        directoryTable.doubleAction = #selector(joinListed)
        directoryScroll.documentView = directoryTable
        directoryScroll.hasHorizontalScroller = true
        directoryScroll.hasVerticalScroller = true
        directoryScroll.autohidesScrollers = true
        addSubview(directoryScroll)
        scroll.documentView = transcript
        list.style = .plain
        list.headerView = nil
        list.rowHeight = chatHeight+2
        list.intercellSpacing = .zero
        list.addTableColumn(NSTableColumn(identifier:.init("nick")))
        list.delegate = self
        list.dataSource = self
        list.target = self
        list.doubleAction = #selector(query)
        people.documentView = list
        for v in [scroll,people] {
            v.hasVerticalScroller = true
            v.scrollerStyle = .overlay
            v.autohidesScrollers = true
            v.drawsBackground = false
            addSubview(v)
        }
        input.isBordered = false
        input.drawsBackground = false
        input.focusRingType = .none
        input.delegate = self
        input.target = self
        input.action = #selector(submit)
        input.setAccessibilityLabel("Message or IRC command")
        addSubview(input)
        client.changed = { [weak self] in self?.schedule() }
        client.loadDemo()
        refresh()
    }
    required init?(coder:NSCoder) { fatalError() }
    func schedule() {
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.async { [weak self] in if self?.scheduled == true { self?.refresh() } }
    }
    func numberOfRows(in tableView:NSTableView) -> Int { tableView === directoryTable ? directoryRows.count : names.count }
    func tableView(_ tableView:NSTableView,viewFor column:NSTableColumn?,row:Int) -> NSView? {
        if tableView === directoryTable, let id = column?.identifier {
            let entry = directoryRows[row]
            let f = tableView.makeView(withIdentifier:id,owner:self) as? ChatField ?? ChatField(labelWithString:"")
            f.identifier = id
            let value = id.rawValue == "Channel" ? entry.name : id.rawValue == "Users" ? String(entry.users) : entry.topic
            f.attributedStringValue = format(Line(time:"",body:value,color:1),stamps:false)
            f.isTopic = id.rawValue == "Topic"
            f.lineBreakMode = .byClipping
            f.toolTip = f.stringValue
            return f
        }
        let f = ChatField(labelWithString:"")
        let nick = String(names[row].drop { "~&@%+".contains($0) })
        let prefix = String(names[row].dropLast(nick.count))
        let mark = prefix.first == "+" ? positive : accent
        let value = NSMutableAttributedString(string:prefix,attributes:[.font:mono(),.foregroundColor:mark])
        value.append(NSAttributedString(string:nick,attributes:[.font:mono(),.foregroundColor:nickInk(nick)]))
        f.attributedStringValue = value
        f.lineBreakMode = .byClipping
        f.toolTip = names[row]
        return f
    }
    @objc func query() {
        guard names.indices.contains(list.clickedRow) else { return }
        client.input("/query " + names[list.clickedRow].drop { "~&@%+".contains($0) })
        focus()
    }
    func focus() { if input.currentEditor() == nil { window?.makeFirstResponder(input) } }
    @objc func submit() {
        let s = input.stringValue
        if browsing && !s.hasPrefix("/") {
            let index = directoryTable.selectedRow
            if directoryRows.indices.contains(index) || directoryRows.count == 1 {
                client.input("/join " + directoryRows[max(0,index)].name)
                refresh()
            }
            return
        }
        guard !s.isEmpty else { return }
        let commandName = s.prefix { !$0.isWhitespace }.lowercased()
        if history.last != s && commandName != "/cs" && commandName != "/chanserv" { history.append(s) }
        if history.count > 100 { history.removeFirst() }
        cursor = history.count
        draft = ""
        input.stringValue = ""
        let command = s.trimmingCharacters(in:.whitespaces).lowercased()
        if command == "/connect" || command == "/server" { connect() }
        else {
            let message = s.replacingOccurrences(of:"␃",with:"\u{3}")
                .replacingOccurrences(of:"␂",with:"\u{2}")
                .replacingOccurrences(of:"␟",with:"\u{1f}")
                .replacingOccurrences(of:"␏",with:"\u{f}")
            let status = client.status
            client.input(message)
            if browsing { filterChannels() }
            if client.status !== status { history.removeAll(); cursor = 0 }
        }
        focus()
    }
    func control(_ control:NSControl,textView:NSTextView,doCommandBy selector:Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveUp(_:)),#selector(NSResponder.moveDown(_:)):
            if cursor == history.count { draft = input.stringValue }
            cursor = max(0,min(history.count,cursor + (selector == #selector(NSResponder.moveUp(_:)) ? -1 : 1)))
            input.stringValue = cursor == history.count ? draft : history[cursor]
            textView.setSelectedRange(NSRange(location:(input.stringValue as NSString).length,length:0))
        case #selector(NSResponder.insertTab(_:)):
            let s = textView.string as NSString
            let before = s.substring(to:textView.selectedRange().location)
            let word = String(before.reversed().prefix { !$0.isWhitespace }.reversed())
            if !word.isEmpty, let n = names.map({ String($0.drop { "~&@%+".contains($0) }) }).first(where:{ fold($0).hasPrefix(fold(word)) }) {
                textView.insertText(n + (before == word ? ": " : " "),replacementRange:NSRange(location:(before as NSString).length-(word as NSString).length,length:(word as NSString).length))
            }
        default: return false
        }
        return true
    }
    func insert(_ s:String) {
        focus()
        if let e = input.currentEditor() as? NSTextView { e.insertText(s,replacementRange:e.selectedRange()) }
    }
    func step(_ n:Int) {
        let a = client.rooms
        let i = a.firstIndex { $0 === client.current } ?? 0
        show(a[(i+n+a.count)%a.count])
    }
    func refresh() {
        scheduled = false
        let r = client.current
        if composing !== r {

                composing?.draft = input.stringValue
            composing = r
            input.stringValue = r.draft
            cursor = history.count
            draft = r.draft
        }
        let switching = drawn !== r
        if switching {
            recent.removeAll { entry in !client.rooms.contains { $0 === entry.room } }
            if let old = drawn, client.rooms.contains(where:{ $0 === old }) {
                recent.append((old,transcript,count,generation))
            }
            if let index = recent.firstIndex(where:{ $0.room === r }) {
                let cached = recent.remove(at:index)
                transcript = cached.view
                count = cached.count
                generation = cached.generation
            } else if drawn != nil {
                transcript = Self.newTranscript()
                generation = -1
            }
            if recent.count > 4 { recent.removeFirst() }
            if scroll.documentView !== transcript { scroll.documentView = transcript }
            drawn = r
        }
        let reset = generation != r.generation || count > r.lines.count
        if switching && !browsing && !directoryRows.isEmpty {
            directoryRows.removeAll()
            directoryTable.reloadData()
        }
        if browsing && (switching || reset || directoryVersion != client.listVersion) {
            directoryVersion = client.listVersion
            directoryTable.rowHeight = chatHeight+2
            directoryTable.backgroundColor = paper
            directoryScroll.backgroundColor = paper
            filterChannels()
        }
        if switching || reset {
            input.placeholderAttributedString = NSAttributedString(string:browsing ? "find a channel or topic" : "try /help",attributes:[.font:interfaceFont,.foregroundColor:secondary,.obliqueness:0.15])
            input.setAccessibilityLabel(browsing ? "Filter channels or topics" : "Message or IRC command")
        }
        let bottom = switching || reset || transcript.visibleRect.maxY >= transcript.bounds.maxY-6
        if reset {
            transcript.textStorage?.beginEditing()
            transcript.textStorage?.setAttributedString(NSAttributedString())
            count = 0
            generation = r.generation
        }
        if count < r.lines.count, let storage = transcript.textStorage {
            storage.beginEditing()
            for l in r.lines.dropFirst(count) {
                if count > 0 { storage.append(NSAttributedString(string:"\n")) }
                storage.append(messageRow(l,stamps:stamps))
                count += 1
            }
            storage.endEditing()
        }
        if reset { transcript.textStorage?.endEditing() }
        if reset || switching || rosterVersion != r.rosterVersion {
            rosterVersion = r.rosterVersion
            names = r.users.values.sorted {
                func rank(_ u:String) -> Int { "~&@%+".firstIndex(of:u.first ?? " ").map { $0.utf16Offset(in:"~&@%+") } ?? 6 }
                let a = rank($0), b = rank($1)
                return a == b ? $0.localizedCaseInsensitiveCompare($1) == .orderedAscending : a < b
            }
            list.reloadData()
        }
        if switching || reset {
            for v in [scroll,people] { v.backgroundColor = paper }
            list.backgroundColor = paper
            transcript.backgroundColor = paper
            input.backgroundColor = canvas
            input.textColor = primary
            input.font = interfaceFont
            if let editor = input.currentEditor() as? NSTextView {
                editor.backgroundColor = canvas
                editor.textColor = primary
                editor.insertionPointColor = accent
            }
        }
        let next = Chrome(tabs:client.rooms.map { String($0.unreadCount) + $0.name },
                          room:ObjectIdentifier(r),nick:client.nick,host:client.host,state:client.state,
                          topic:r.topic,users:names.count,stamps:stamps)
        if chrome != next {
            chrome = next
            needsLayout = true
            layoutSubtreeIfNeeded()
            needsDisplay = true
        }
        transcript.anchor()
        if bottom { transcript.scrollToEndOfDocument(nil) }
    }
    func restyle(_ index:Int) {
        if theme != index {
            theme = index
            loadTypography()
        }
        colours = palette(theme).map(rgb)
        preferences.set(index,forKey:"workspaceTheme")
        preferences.set(["font":family,"size":pointSize,"gap":lineGap,"smooth":smoothText ? 1 : 0],forKey:"typography.\(theme)")
        preferences.set(stamps,forKey:"inlineTimestamps")
        updateFont()
        list.rowHeight = chatHeight+2
        chrome = nil
        settings?.sync()
        recent.removeAll()
        generation = -1
        refresh()
    }
    func resizeText(_ delta:Int) {
        guard let index = textSizes.firstIndex(of:pointSize) else { return }
        pointSize = delta == 0 ? defaultChatSize : textSizes[min(textSizes.count-1,max(0,index+delta))]
        restyle(theme)
    }

    func toggleTime() {
        stamps.toggle()
        restyle(theme)
    }
    private func actions(_ titles:[String],at x:CGFloat,y:CGFloat = 101) {
        popup(titles,#selector(command(_:)),x,y)
    }
    private func nextUnread() {
        if let room = client.rooms.first(where:{ $0.unread }) { show(room) }
        else { actions(["Windows","Channels List"],at:bounds.width-232,y:63) }
    }
    override func layout() {
        super.layout()
        let w = bounds.width,h = bounds.height,l = left,u = usersWidth
        let bottom = h-entryHeight
        if dropdown.superview != nil && !bounds.contains(dropdown.frame) { dropdown.dismiss() }
        tree.isHidden = !treeVisible
        if treeVisible {
            tree.frame = NSRect(x:0,y:101,width:l-1,height:h-101)
            branches.reload()
        }
        let area = NSRect(x:l,y:101,width:w-l-u,height:bottom-101)
        directoryScroll.isHidden = !browsing
        scroll.isHidden = browsing
        people.isHidden = u == 0
        if browsing { directoryScroll.frame = area.insetBy(dx:10,dy:0) }
        let pinned = scroll.contentView.bounds.maxY >= transcript.bounds.maxY-6
        scroll.frame = area
        transcript.setFrameSize(NSSize(width:scroll.contentSize.width,height:max(transcript.frame.height,scroll.contentSize.height)))
        transcript.anchor()
        if pinned { transcript.scrollToEndOfDocument(nil) }
        if u > 0 {
            people.frame = NSRect(x:w-u+10,y:109,width:u-20,height:bottom-109)
            list.tableColumns[0].width = people.contentSize.width
        }
        let inputX = l+20+min(ceil((promptText as NSString).size(withAttributes:[.font:interfaceFont]).width),floor((w-l)/3))
        input.frame = NSRect(x:inputX,y:h-entryHeight+9,width:w-inputX-12,height:22)
        var index = 0
        func tool(_ icon:String,_ title:String,_ x:CGFloat,_ y:CGFloat,_ quiet:Bool = false,_ action:@escaping (Desk)->Void) {
            let key:Key
            if index < keys.count { key = keys[index] }
            else {
                key = Key()
                key.isBordered = false
                key.target = key
                key.action = #selector(Key.runAction)
                addSubview(key)
                keys.append(key)
            }
            index += 1
            if icon == "menu" {
                let width = ceil((title as NSString).size(withAttributes:[.font:interfaceFont]).width)+18
                key.frame = NSRect(x:x,y:31,width:width,height:32)
            } else { key.frame = NSRect(x:floor(x)-14,y:y-14,width:28,height:28) }
            key.kind = icon == "menu" ? "menu" : quiet ? "quiet" : "tool"
            key.icon = icon
            key.caption = title
            key.setAccessibilityLabel(title)
            key.toolTip = title
            key.actionBlock = { [weak self] in if let self { action(self) } }
            key.needsDisplay = true
        }
        tool("logo","Connect to server",20,47) { $0.connect() }
        var menuX:CGFloat = 39
        for title in ["File","View","Favorites","Tools","Commands","Window","Help"] {
            let x = menuX
            tool("menu",title,x,47) { $0.showMenu(title,x,63) }
            menuX = keys[index-1].frame.maxX
        }
        if w-menuX > 192 {
            tool("magnifyingglass","Search messages",w-165,47) { d in
                d.window?.makeFirstResponder(d.transcript)
                let item = NSMenuItem()
                item.tag = NSTextFinder.Action.showFindInterface.rawValue
                d.transcript.performFindPanelAction(item)
            }
            tool("bell","Next unread conversation",w-130,47) { $0.nextUnread() }
        }
        tool("list.bullet","Channels List",w-95,47) { $0.openList() }
        tool("plus","Join channel",w-60,47) { $0.prompt(true) }
        tool("gearshape.fill","Appearance",w-25,47) { $0.colors() }
        tool(treeVisible ? "chevron.left.2" : "chevron.right.2","Server Tree",treeVisible ? l-26 : 16,82,true) { $0.toggleTree() }
        let countWidth = max(28,ceil((String(names.count) as NSString).size(withAttributes:[.font:interfaceFont]).width))
        tool("gearshape.fill","Channel options",client.current.channel ? w-countWidth-66 : w-25,82) { $0.actions(["Channels List","Join Channel…","Change Nickname…","Timestamps","Appearance…","Close Conversation"],at:w-240) }
        if client.current.channel {
            tool("person.3.fill","Toggle members",w-countWidth-32,82) { $0.membersVisible.toggle(); $0.updateLayout() }
        }
        while keys.count > index { keys.removeLast().removeFromSuperview() }
        needsDisplay = true
    }
    override func mouseDown(with event:NSEvent) {
        let p = convert(event.locationInWindow,from:nil)
        if p.y < 31 { window?.performDrag(with:event) }
        else if p.y > bounds.height-entryHeight { focus() }
    }
    override func draw(_ dirtyRect:NSRect) {
        let w = bounds.width,h = bounds.height,l = left,u = usersWidth,bottom = h-entryHeight
        fill(dirtyRect,canvas)
        fill(NSRect(x:0,y:0,width:w,height:31),rgb(0x0c0c0c))
        fill(NSRect(x:l,y:101,width:w-l,height:bottom-101),paper)
        func rule(_ x:CGFloat,_ y:CGFloat,_ width:CGFloat,_ height:CGFloat) {
            fill(NSRect(x:x,y:y,width:width,height:height),divider)
        }
        func text(_ s:String,_ x:CGFloat,_ y:CGFloat,_ width:CGFloat,_ color:NSColor) {
            label(s,NSRect(x:x,y:y-11,width:max(0,width),height:22),color,interfaceFont)
        }
        func length(_ s:String)->CGFloat { ceil((s as NSString).size(withAttributes:[.font:interfaceFont]).width) }
        if treeVisible {
            rule(l-1,63,1,h-63)
            text(client.nick,12,80,l-56,accent)
        }
        rule(0,62,w,1)
        rule(0,100,w,1)
        rule(l,bottom,w-l,1)
        if u > 0 { rule(w-u,101,1,bottom-101) }
        let r = client.current
        let x = l+(treeVisible ? 12 : 36)
        let countWidth = max(28,length(String(names.count)))
        let controlsWidth:CGFloat = r.channel ? 86+countWidth : 42
        let titleWidth = min(length(r.name),floor((w-x-controlsWidth)*0.52))
        text(r.name,x,81,titleWidth+1,accent)
        let sep = x+titleWidth+12
        rule(sep,72,1,19)
        let topic = r.topic.isEmpty ? (client.demo ? "Offline demo" : client.state) : r.topic
        let topicWidth = max(0,w-sep-20-controlsWidth)
        let topicRect = NSRect(x:sep+12,y:63,width:topicWidth,height:37)
        drawTopic(topic,in:topicRect)
        if r.channel {
            let count = String(names.count)
            text(count,w-12-length(count),81,length(count)+1,secondary)
        }
        text(promptText,l+12,h-19,input.frame.minX-l-18,accent)
    }
}
