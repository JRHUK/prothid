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
        if icon == "connect" || icon == "options" || icon == "saved" {
            let button = icon == "connect"
            if button || isHighlighted {
                (button ? (isHighlighted ? secondary : accent) : selectionFill).setFill()
                NSBezierPath(roundedRect:bounds,xRadius:7,yRadius:7).fill()
            }
            label(caption,bounds,button ? canvas : primary,.systemFont(ofSize:13,weight:button ? .semibold : .medium),center:true)
            return
        }
        if isHighlighted { fill(bounds,rgb(0x2c2a2e)) }
        if kind == "menu" {
            label(caption,bounds.offsetBy(dx:0,dy:-1),isHighlighted ? accent : primary,menuFont,center:true)
            return
        }
        if icon == "logo" { DesktopIcon.drawLogo(in:bounds.insetBy(dx:3,dy:3)); return }
        let color = icon == "arrow.down.circle.fill" ? positive : kind == "quiet" ? secondary : accent
        let size:CGFloat = icon == "person.2" ? 12 : 14
        let config = NSImage.SymbolConfiguration(pointSize:size,weight:.medium).applying(.init(paletteColors:[color]))
        if let image = NSImage(systemSymbolName:icon,accessibilityDescription:nil)?.withSymbolConfiguration(config) {
            let center = bounds.midX
            image.draw(in:NSRect(x:floor(center-image.size.width/2),y:floor(bounds.midY-image.size.height/2),width:image.size.width,height:image.size.height),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
        }
    }
}

final class RoomTree: NSView {
    weak var desk:Desk?
    private var rows = [(String,Int,Room?,IRC)]()
    private let rowHeight:CGFloat = 26
    private var indent:CGFloat { bounds.width < 172 ? 14 : 17 }
    static let contentInset:CGFloat = 9
    private let rootX = contentInset + 5
    private var branches = [(Int,Int)]()
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override var isFlipped:Bool { true }
    func reload() {
        guard let d = desk else { return }
        rows.removeAll(keepingCapacity:true)
        branches.removeAll(keepingCapacity:true)
        let hosts = Dictionary(grouping:d.servers) { $0.host.lowercased() }
        for c in d.servers {
            let root = rows.count
            let duplicate = (hosts[c.host.lowercased()]?.count ?? 0) > 1
            let title = c.host.uppercased() + (duplicate ? ":\(c.port) \(c.nick)" : "")
            rows.append((title,0,c.status,c))
            if c.collapsed.contains("network") { continue }
            rows.append((c.directory.name,1,c.directory,c))
            var last = rows.count-1
            for channel in [true,false] {
                let rooms = c.rooms.dropFirst().filter { $0 !== c.directory && $0.channel == channel }
                if rooms.isEmpty { continue }
                let folder = channel ? "Channels" : "Queries"
                last = rows.count
                rows.append(("\(folder) (\(rooms.count))",1,nil,c))
                if !c.collapsed.contains(folder) {
                    for r in rooms { rows.append((r.name,2,r,c)) }
                }
            }
            branches.append((root,last))
        }
        frame.size = NSSize(width:d.tree.contentSize.width,height:max(d.tree.contentSize.height,CGFloat(rows.count)*rowHeight+6))
        needsDisplay = true
    }
    func reveal(_ room:Room) {
        if let i = rows.firstIndex(where:{ $0.2 === room }) {
            scrollToVisible(NSRect(x:0,y:CGFloat(i)*rowHeight+3,width:bounds.width,height:rowHeight))
        }
    }
    override func draw(_ rect:NSRect) {
        fill(rect,shell)
        if let current = desk?.client.current,let index = rows.firstIndex(where:{ $0.2 === current }) {
            let y = CGFloat(index)*rowHeight+3
            selectionFill.setFill()
            NSBezierPath(roundedRect:NSRect(x:0,y:y,width:bounds.width,height:rowHeight),xRadius:4,yRadius:4).fill()
        }
        let lines = NSBezierPath()
        lines.lineWidth = 1
        lines.setLineDash([1,2],count:2,phase:0)
        func branch(_ x:CGFloat,_ y:CGFloat,_ endX:CGFloat,_ endY:CGFloat) {
            lines.move(to:NSPoint(x:x+0.5,y:y+0.5))
            lines.line(to:NSPoint(x:endX+0.5,y:endY+0.5))
        }
        let mid = 3 + floor(rowHeight/2)
        for (root,last) in branches { branch(rootX+indent,mid+CGFloat(root)*rowHeight+8,rootX+indent,mid+CGFloat(last)*rowHeight) }
        for (i,(_,depth,_,_)) in rows.enumerated() {
            let y = mid + CGFloat(i)*rowHeight
            let x = rootX + CGFloat(depth)*indent
            if depth > 0 { branch(x,y,x+9,y) }
            if depth == 2 { branch(x,y-rowHeight+(rows[i-1].1 == 1 ? 8 : 0),x,y) }
        }
        rgb(0x57535d).setStroke()
        lines.stroke()
        for (i,(title,depth,room,c)) in rows.enumerated() {
            let y = CGFloat(i)*rowHeight+3
            if y+rowHeight < rect.minY || y > rect.maxY { continue }
            let x = rootX + CGFloat(depth)*indent
            let cy = y+floor(rowHeight/2)
            if depth == 0 || room == nil {
                let key = depth == 0 ? "network" : String(title.prefix { $0 != " " })
                let box = NSRect(x:x-5,y:cy-5,width:11,height:11)
                fill(box,secondary)
                fill(box.insetBy(dx:1,dy:1),shell)
                fill(NSRect(x:x-3,y:cy,width:7,height:1),accent)
                if c.collapsed.contains(key) { fill(NSRect(x:x,y:cy-3,width:1,height:7),accent) }
            }
            if depth == 0 {
                (c.online ? positive : c.state == "Offline" ? danger : warning).setFill()
                NSBezierPath(ovalIn:NSRect(x:x+indent-3,y:cy-3,width:7,height:7)).fill()
            }
            let start = x + (depth == 0 ? 28 : 12)
            let count = room?.unreadCount ?? 0
            let badge = count > 0 ? String(count) : ""
            let size = ceil((badge as NSString).size(withAttributes:[.font:interfaceFont]).width)
            let tint = room?.mentioned == true ? warning : count > 0 ? accent : primary
            label(title,NSRect(x:start,y:y,width:max(0,bounds.width-start-size-(count > 0 ? 16 : Self.contentInset)),height:rowHeight),tint,interfaceFont)
            if count > 0 { label(badge,NSRect(x:bounds.width-size-12,y:y,width:size+2,height:rowHeight),tint,interfaceFont) }
        }
    }
    override func mouseDown(with event:NSEvent) {
        let p = convert(event.locationInWindow,from:nil)
        let i = Int(floor((p.y-3)/rowHeight))
        guard rows.indices.contains(i),let d = desk else { return }
        let (title,depth,room,c) = rows[i]
        if let room, depth != 0 || p.x > rootX+8 {
            d.activate(c,room:room)
        } else {
            let key = depth == 0 ? "network" : String(title.prefix { $0 != " " })
            if !c.collapsed.insert(key).inserted { c.collapsed.remove(key) }
            reload()
        }
    }
}

final class Desk: NSView, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    private(set) var client = IRC()
    private(set) var servers = [IRC]()
    var welcoming:Bool { servers.isEmpty }
    private var hasSavedServers = !ServerProfile.saved.isEmpty
    private var welcomeError = ""
    private var addressBox:NSRect {
        NSRect(x:floor(bounds.midX)-222,y:floor(bounds.midY)+38,width:444,height:52)
    }
    func refreshSavedServers() {
        hasSavedServers = !ServerProfile.saved.isEmpty
        if welcoming { updateLayout() }
    }
    private func observe(_ server:IRC) {
        server.changed = { [weak self] in self?.schedule() }
        server.addServer = { [weak self] in self?.addServer($0,$1,$2,$3,$4) }
    }
    func addServer(_ host:String,_ port:UInt16,_ tls:Bool,_ nick:String,_ join:String) {
        let server = IRC()
        observe(server)
        server.connect(host,port:port,tls:tls,name:nick,join:join)
        if welcoming { input.stringValue = ""; welcomeError = "" }
        servers.append(server)
        treeVisible = true
        activate(server,room:server.status)
        branches.reveal(server.status)
    }
    func activate(_ server:IRC,room:Room) {
        client.active = false
        client = server
        client.active = true
        if room === server.directory && !server.rooms.contains(where:{ $0 === room }) {
            server.select(server.status)
            refresh()
            openList()
        } else {
            server.select(room)
            refresh()
            focus()
        }
    }
    func closeServer() {
        guard !welcoming else { return }
        if client.state != "Offline" { client.disconnect() }
        servers.removeAll { $0 === client }
        if servers.isEmpty {
            client = IRC()
            observe(client)
            input.stringValue = ""
            branches.reload()
            refresh()
            focus()
            return
        }
        let next = servers[servers.count-1]
        activate(next,room:next.current)
        branches.reveal(next.current)
    }
    let directoryScroll = NSScrollView()
    let directoryTable = NSTableView()
    private var directoryRows = [ChannelEntry]()
    private var directoryVersion = -1
    private var browsing:Bool { client.current === client.directory }

    func handleToolbarPress(_ event:NSEvent) -> Bool {
        let point = convert(event.locationInWindow,from:nil)
        guard point.y >= interior.minY, point.y < menuBottom,
              let key = keys.first(where: { $0.frame.midY < menuBottom && $0.frame.minX <= point.x && point.x < $0.frame.maxX })
        else { return false }
        key.performClick(nil)
        return true
    }

    func openList() {
        guard client.online else { connect(); return }
        client.requestList()
        refresh()
        updateLayout()
        focus()
    }
    private var filterTask:Task<Void,Never>?
    private var joinWhenFiltered = false
    private func displayChannels(_ entries:[ChannelEntry]) {
        directoryRows = entries
        directoryTable.deselectAll(nil)
        directoryTable.reloadData()
    }
    private func filterChannels() {
        joinWhenFiltered = false
        filterTask?.cancel()
        filterTask = nil
        let query = input.stringValue
        let entries = client.channels
        guard !query.isEmpty && !query.hasPrefix("/") else { displayChannels(entries); return }
        let matches:@Sendable (ChannelEntry)->Bool = {
            $0.name.localizedCaseInsensitiveContains(query) || $0.topic.localizedCaseInsensitiveContains(query)
        }
        if entries.count < 1000 { displayChannels(entries.filter(matches)); return }
        displayChannels([])
        filterTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let worker = Task.detached(priority:.userInitiated) {
                var results = [ChannelEntry]()
                for entry in entries {
                    if Task.isCancelled { break }
                    if matches(entry) { results.append(entry) }
                }
                return results
            }
            let results = await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
            guard !Task.isCancelled,let self,self.browsing,self.input.stringValue == query else { return }
            self.filterTask = nil
            self.displayChannels(results)
            if self.joinWhenFiltered && results.count == 1 { self.submit() }
        }
    }
    func controlTextDidChange(_ notification:Notification) {
        if welcoming && !welcomeError.isEmpty { welcomeError = ""; needsDisplay = true }
        if browsing { filterChannels(); setNeedsDisplay(composer) }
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
    var readyVersion:String?

    private var history:[String] {
        get { client.history }
        set { client.history = newValue }
    }
    var cursor = 0, draft = ""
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
    var left:CGFloat { treeVisible && !welcoming ? min(250,max(184,floor(bounds.width*0.24))) : 0 }
    var usersWidth:CGFloat { client.current.channel && membersVisible && bounds.width >= 820 ? min(180,floor(bounds.width*0.19)) : 0 }
    private let rim:CGFloat = 8
    private let composerColor = rgb(0x2a2a2e)
    private var workspace:NSRect {
        let x = max(left,rim)
        return NSRect(x:x,y:rim,width:bounds.width-x-rim,height:bounds.height-2*rim)
    }
    private var interior:NSRect { workspace.insetBy(dx:1,dy:1) }
    private var menuBottom:CGFloat { interior.minY+39 }
    private var headerBottom:CGFloat { menuBottom+38 }
    private var toolbarY:CGFloat { interior.minY+19 }
    private func toolbarX(_ column:Int) -> CGFloat {
        interior.maxX - 20 - CGFloat(column)*35
    }
    private var sidebarAxis:CGFloat { bounds.maxX-toolbarX(0) }
    private var sidebarInset:CGFloat {
        sidebarAxis - (window?.standardWindowButton(.closeButton)?.frame.width ?? 14)/2
    }
    private var countWidth:CGFloat {
        max(28,ceil((String(names.count) as NSString).size(withAttributes:[.font:interfaceFont]).width))
    }
    private var topicShift:CGFloat { client.current.channel ? countWidth-28 : 0 }
    private var topicY:CGFloat { menuBottom+19 }
    private var composer:NSRect {
        NSRect(x:interior.minX+8,y:interior.maxY-42,width:interior.width-16,height:34)
    }
    var entryHeight:CGFloat { bounds.height-composer.minY+8 }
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
        branches.desk = self
        tree.documentView = branches
        tree.backgroundColor = shell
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
        observe(client)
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
        let id = NSUserInterfaceItemIdentifier("nick")
        let f = tableView.makeView(withIdentifier:id,owner:self) as? ChatField ?? ChatField(labelWithString:"")
        f.identifier = id
        let nick = String(names[row].drop { "~&@%+".contains($0) })
        let prefix = String(names[row].dropLast(nick.count))
        let mark = paper.brightnessComponent > 0.65 ? colours[6] : prefix.first == "+" ? positive : colours[4]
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
    var launchAddress:String {
        let value = input.stringValue.trimmingCharacters(in:.whitespaces)
        let parts = value.split(maxSplits:1,whereSeparator:{ $0.isWhitespace })
        if let command = parts.first?.lowercased(), command == "/server" || command == "/connect" {
            return parts.count == 2 ? String(parts[1]) : ""
        }
        return value
    }
    var launchEndpoint:(host:String,port:UInt16,tls:Bool)? {
        let address = launchAddress
        if let endpoint = IRC.endpoint(address) { return endpoint }
        let host:String, port:String
        if address.hasPrefix("["),let split = address.range(of:"]:") {
            host = String(address.dropFirst()[..<split.lowerBound])
            port = String(address[split.upperBound...])
        } else {
            let parts = address.split(separator:":",omittingEmptySubsequences:false)
            guard parts.count == 2 else { return nil }
            host = String(parts[0])
            port = String(parts[1])
        }
        guard !host.isEmpty, !port.isEmpty, !address.contains(where:{ $0.isWhitespace }) else { return nil }
        return IRC.endpoint(host+" "+port)
    }
    @objc func submit() {
        let s = input.stringValue
        if welcoming {
            if launchAddress.isEmpty { connect(); return }
            guard let endpoint = launchEndpoint, IRC.valid(endpoint.host) else {
                welcomeError = "Enter a hostname or IP, optionally followed by a port."
                needsDisplay = true
                focus()
                return
            }
            addServer(endpoint.host,endpoint.port,endpoint.tls,IRC.defaultNickname,"")
            return
        }
        if browsing && !s.hasPrefix("/") {
            if filterTask != nil { joinWhenFiltered = true; return }
            let index = directoryTable.selectedRow
            if directoryRows.indices.contains(index) || directoryRows.count == 1 {
                client.input("/join " + directoryRows[max(0,index)].name)
                refresh()
            }
            return
        }
        guard !s.isEmpty else { return }
        let sensitive = IRC.sensitive(s)
        if history.last != s && !sensitive { history.append(s) }
        if history.count > 100 { history.removeFirst() }
        cursor = history.count
        draft = ""
        input.stringValue = ""
        client.current.draft = ""
        if sensitive {
            client.input(s)
            if browsing { filterChannels(); setNeedsDisplay(composer) }
            focus()
            return
        }
        let command = s.trimmingCharacters(in:.whitespaces).lowercased()
        if command == "/connect" || command == "/server" { connect() }
        else {
            let message = s.replacingOccurrences(of:"␃",with:"\u{3}")
                .replacingOccurrences(of:"␂",with:"\u{2}")
                .replacingOccurrences(of:"␟",with:"\u{1f}")
                .replacingOccurrences(of:"␏",with:"\u{f}")
            client.input(message)
            if browsing { filterChannels(); setNeedsDisplay(composer) }
        }
        focus()
    }
    func control(_ control:NSControl,textView:NSTextView,doCommandBy selector:Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveUp(_:)),#selector(NSResponder.moveDown(_:)):
            if cursor == history.count { draft = IRC.sensitive(input.stringValue) ? "" : input.stringValue }
            cursor = max(0,min(history.count,cursor + (selector == #selector(NSResponder.moveUp(_:)) ? -1 : 1)))
            input.stringValue = cursor == history.count ? draft : history[cursor]
            if browsing { filterChannels() }
            textView.setSelectedRange(NSRange(location:(input.stringValue as NSString).length,length:0))
        case #selector(NSResponder.insertTab(_:)):
            let s = textView.string as NSString
            let before = s.substring(to:textView.selectedRange().location)
            let word = String(before.reversed().prefix { !$0.isWhitespace }.reversed())
            let prefix = fold(word)
            if !word.isEmpty, let n = names.lazy.map({ String($0.drop { "~&@%+".contains($0) }) }).first(where:{ fold($0).hasPrefix(prefix) }) {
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
            if let composing { composing.draft = IRC.sensitive(input.stringValue) ? "" : input.stringValue }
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
        if switching && !browsing {
            filterTask?.cancel()
            filterTask = nil
            if !directoryRows.isEmpty { displayChannels([]) }
        }
        if browsing && (switching || reset || directoryVersion != client.listVersion) {
            directoryVersion = client.listVersion
            directoryTable.rowHeight = chatHeight+2
            directoryTable.backgroundColor = paper
            directoryScroll.backgroundColor = paper
            filterChannels()
        }
        if switching || reset {
            input.placeholderAttributedString = browsing ? nil : NSAttributedString(string:welcoming ? "Server address" : "try /help",attributes:[.font:interfaceFont,.foregroundColor:secondary,.obliqueness:welcoming ? 0 : 0.15])
            input.setAccessibilityLabel(welcoming ? "Server address and optional port" : browsing ? "Filter channels or topics" : "Message or IRC command")
        }
        let textChanged = switching || reset || count != r.lines.count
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
            input.backgroundColor = composerColor
            input.textColor = primary
            input.font = interfaceFont
            if let editor = input.currentEditor() as? NSTextView {
                editor.backgroundColor = composerColor
                editor.textColor = primary
                editor.insertionPointColor = accent
            }
        }
        let next = Chrome(tabs:servers.flatMap { server in
            [server.state,server.nick] + server.rooms.map { String($0.unreadCount) + $0.name }
        },
                          room:ObjectIdentifier(r),nick:client.nick,host:client.host,state:client.state,
                          topic:r.topic,users:names.count,stamps:stamps)
        if chrome != next {
            let previous = chrome
            chrome = next
            if let previous, previous.room == next.room, previous.nick == next.nick,
               previous.users == next.users, previous.stamps == next.stamps {
                if treeVisible && previous.tabs != next.tabs { branches.reload() }
                if previous.state != next.state || previous.topic != next.topic {
                    setNeedsDisplay(NSRect(x:interior.minX,y:menuBottom,width:interior.width,height:headerBottom-menuBottom))
                }
            } else {
                updateLayout()
            }
        }
        if textChanged {
            transcript.anchor()
            if bottom { transcript.scrollToEndOfDocument(nil) }
        }
    }
    func restyle(_ index:Int) {
        theme = index
        colours = palette(theme).map(rgb)
        preferences.set(index,forKey:"workspaceTheme")
        preferences.set(stamps,forKey:"inlineTimestamps")
        list.rowHeight = chatHeight+2
        chrome = nil
        settings?.sync()
        recent.removeAll()
        generation = -1
        refresh()
    }
    func toggleTime() {
        stamps.toggle()
        restyle(theme)
    }
    private func actions(_ titles:[String],y:CGFloat? = nil) {
        popup(titles,#selector(command(_:)),interior.maxX,y ?? headerBottom,alignRight:true)
    }
    private func nextUnread() {
        for server in [client] + servers.filter({ $0 !== client }) {
            if let room = server.rooms.first(where:{ $0.unread }) {
                server.collapsed.removeAll()
                activate(server,room:room)
                branches.reveal(room)
                return
            }
        }
        actions(["Windows","Channel List"],y:menuBottom)
    }
    func alignWindowButtons() {
        guard let window, !window.styleMask.contains(.fullScreen),
              let close = window.standardWindowButton(.closeButton),
              let bar = close.superview else { return }
        let target = bar.convert(NSPoint(x:sidebarAxis,y:toolbarY),from:self)
        let dx = target.x-close.frame.midX, dy = target.y-close.frame.midY
        guard dx != 0 || dy != 0 else { return }
        for type in [NSWindow.ButtonType.closeButton,.miniaturizeButton,.zoomButton] {
            guard let button = window.standardWindowButton(type), button.superview === bar else { continue }
            button.setFrameOrigin(button.frame.offsetBy(dx:dx,dy:dy).origin)
        }
    }
    override func layout() {
        super.layout()
        alignWindowButtons()
        let w = interior.maxX,h = bounds.height,l = interior.minX,u = usersWidth
        let bottom = h-entryHeight
        if dropdown.superview != nil && !bounds.contains(dropdown.frame) { dropdown.dismiss() }
        tree.isHidden = welcoming || !treeVisible
        if !tree.isHidden {
            let margin = sidebarInset-RoomTree.contentInset
            tree.frame = NSRect(x:margin,y:headerBottom,width:left-2*margin,height:interior.maxY-headerBottom)
            branches.reload()
        }
        let area = NSRect(x:l,y:headerBottom,width:w-l-u,height:bottom-headerBottom)
        directoryScroll.isHidden = !browsing
        scroll.isHidden = browsing || welcoming
        people.isHidden = u == 0
        if browsing { directoryScroll.frame = area.insetBy(dx:10,dy:0) }
        let pinned = scroll.contentView.bounds.maxY >= transcript.bounds.maxY-6
        scroll.frame = area
        transcript.setFrameSize(NSSize(width:scroll.contentSize.width,height:max(transcript.frame.height,scroll.contentSize.height)))
        transcript.anchor()
        if pinned { transcript.scrollToEndOfDocument(nil) }
        if u > 0 {
            people.frame = NSRect(x:w-u+10,y:headerBottom+8,width:u-20,height:bottom-headerBottom-8)
            list.tableColumns[0].width = people.contentSize.width
        }
        let inputX = composer.minX+20+min(ceil((promptText as NSString).size(withAttributes:[.font:interfaceFont]).width),floor((w-l)/3))
        input.frame = NSRect(x:inputX,y:composer.midY-(browsing ? 8.5 : 10),width:composer.maxX-inputX-12,height:22)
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
                let width = ceil((title as NSString).size(withAttributes:[.font:menuFont]).width)+(w<815 ? 12 : 18)
                key.frame = NSRect(x:x,y:interior.minY,width:width,height:menuBottom-interior.minY)
            } else if y == toolbarY {
                key.frame = NSRect(x:x-17,y:y-19,width:34,height:38)
            } else { key.frame = NSRect(x:floor(x)-14,y:y-14,width:28,height:28) }
            key.kind = icon == "menu" ? "menu" : quiet ? "quiet" : "tool"
            if key.state != .off { key.state = .off }
            key.icon = icon
            key.caption = title
            key.setAccessibilityLabel(title)
            key.toolTip = title
            key.actionBlock = { [weak self] in if let self { action(self) } }
            key.needsDisplay = true
        }
        if !welcoming { tool("logo","Quick Connect",treeVisible ? sidebarAxis : 60,topicY) { $0.quickConnect() } }
        var menuX:CGFloat = treeVisible && !welcoming ? l+10 : 108
        let titles = welcoming ? ["File","View","Tools","Help"] : ["File","View","Favorites","Tools","Commands","Window","Help"]
        for title in titles {
            let x = menuX
            tool("menu",title,x,toolbarY) { $0.showMenu(title,x,$0.menuBottom) }
            menuX = keys[index-1].frame.maxX
        }
        if let readyVersion {
            let column = welcoming ? 1 : w-menuX > 225 ? 5 : 3
            let x = treeVisible && toolbarX(column)-17 < menuX ? l-24 : toolbarX(column)
            tool("arrow.down.circle.fill","Install Prothid \(readyVersion)…",x,toolbarY) { _ in delegate.checkForUpdates() }
        }
        if welcoming {
            tool("gearshape","Appearance",toolbarX(0),toolbarY) { $0.colors() }
            let box = addressBox
            input.frame = NSRect(x:box.minX+18,y:box.midY-10,width:box.width-136,height:22)
            tool("connect","Connect",0,0) { $0.submit() }
            keys[index-1].frame = NSRect(x:box.maxX-102,y:box.minY+8,width:94,height:36)
            tool("options","Connection settings",0,0) { $0.connect() }
            keys[index-1].frame = NSRect(x:box.midX-(hasSavedServers ? 145 : 75),y:box.maxY+12,width:150,height:30)
            if hasSavedServers {
                tool("saved","Saved servers  ▾",0,0) { $0.quickConnect() }
                keys[index-1].frame = NSRect(x:box.midX+13,y:box.maxY+12,width:132,height:30)
            }
        } else {
            if w-menuX > (readyVersion == nil ? 192 : 225) {
                tool("magnifyingglass",browsing ? "Filter channels" : "Search messages",toolbarX(4),toolbarY) { d in
                    if d.browsing {
                        d.focus()
                        d.input.selectText(nil)
                        return
                    }
                    d.window?.makeFirstResponder(d.transcript)
                    let item = NSMenuItem()
                    item.tag = NSTextFinder.Action.showFindInterface.rawValue
                    d.transcript.performFindPanelAction(item)
                }
                tool("bell","Next unread conversation",toolbarX(3),toolbarY) { $0.nextUnread() }
            }
            tool("list.bullet","Channel List",toolbarX(2),toolbarY) { $0.openList() }
            tool("plus","Join channel",toolbarX(1),toolbarY) { $0.prompt(true) }
            tool("gearshape","Appearance",toolbarX(0),toolbarY) { $0.colors() }
            tool("sidebar.left","Server Tree",treeVisible ? l-22 : 28,topicY,true) { $0.toggleTree() }
            tool("slider.horizontal.3","Channel options",toolbarX(client.current.channel ? 2 : 0)-topicShift,topicY) { $0.actions(["Channel List","Join Channel…","Change Nickname…","Timestamps","Appearance…","Close Conversation"]) }
            if client.current.channel {
                tool("person.2","Toggle members",toolbarX(1)-topicShift,topicY) { $0.membersVisible.toggle(); $0.updateLayout() }
            }
        }
        while keys.count > index { keys.removeLast().removeFromSuperview() }
        needsDisplay = true
    }
    override func mouseDown(with event:NSEvent) {
        let p = convert(event.locationInWindow,from:nil)
        if p.y < menuBottom { window?.performDrag(with:event) }
        else if p.y > bounds.height-entryHeight { focus() }
    }
    override func draw(_ dirtyRect:NSRect) {
        let w = interior.maxX,h = bounds.height,l = interior.minX,u = usersWidth,bottom = h-entryHeight

        fill(dirtyRect,shell)
        func insetPanel(_ frame:NSRect,_ radius:CGFloat,_ color:NSColor,_ alpha:CGFloat) {
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSBezierPath(roundedRect:frame,xRadius:radius,yRadius:radius).addClip()
            fill(frame,color)
            fill(frame,white.withAlphaComponent(alpha))
            let inner = frame.insetBy(dx:1,dy:1)
            NSBezierPath(roundedRect:inner,xRadius:radius-1,yRadius:radius-1).addClip()
            fill(inner,color)
            fill(NSRect(x:inner.minX,y:inner.minY,width:inner.width,height:1),white.withAlphaComponent(0.04))
        }
        insetPanel(workspace,12,canvas,0.08)
        if welcoming {
            fill(NSRect(x:l,y:menuBottom-1,width:w-l,height:1),divider)
            let box = addressBox
            DesktopIcon.drawLogo(in:NSRect(x:box.midX-32,y:box.minY-150,width:64,height:64))
            label("Connect to a server",NSRect(x:box.minX,y:box.minY-68,width:box.width,height:40),accent,.systemFont(ofSize:28,weight:.semibold),center:true)
            insetPanel(box,12,composerColor,0.14)
            if !welcomeError.isEmpty {
                label(welcomeError,NSRect(x:box.minX,y:box.maxY+46,width:box.width,height:20),danger,.systemFont(ofSize:13),center:true)
            }
            return
        }
        insetPanel(composer,10,composerColor,0.09)
        fill(NSRect(x:l,y:headerBottom,width:w-l,height:bottom-headerBottom),paper)
        func rule(_ x:CGFloat,_ y:CGFloat,_ width:CGFloat,_ height:CGFloat) {
            fill(NSRect(x:x,y:y,width:width,height:height),divider)
        }
        func text(_ s:String,_ x:CGFloat,_ y:CGFloat,_ width:CGFloat,_ color:NSColor) {
            label(s,NSRect(x:x,y:y-11,width:max(0,width),height:22),color,interfaceFont)
        }
        func length(_ s:String)->CGFloat { ceil((s as NSString).size(withAttributes:[.font:interfaceFont]).width) }
        if treeVisible {
            text(client.nick,sidebarInset+33,topicY-1,l-sidebarInset-77,accent)
        }
        rule(l,menuBottom-1,w-l,1)
        rule(l,headerBottom-1,w-l,1)
        rule(l,bottom,w-l,1)
        if u > 0 { rule(w-u,headerBottom,1,bottom-headerBottom) }
        let r = client.current
        let x = l+(treeVisible ? 12 : 78)
        let controlsWidth = w-toolbarX(r.channel ? 2 : 0)+topicShift+14
        let titleWidth = min(length(r.name),floor((w-x-controlsWidth)*0.52))
        text(r.name,x,topicY-1,titleWidth+1,accent)
        let sep = x+titleWidth+12
        rule(sep,topicY-10,1,19)
        let topic = r.topic.isEmpty ? client.state : r.topic
        let topicWidth = max(0,w-sep-9-controlsWidth)
        let topicRect = NSRect(x:sep+1,y:menuBottom,width:topicWidth,height:headerBottom-menuBottom-1)
        drawTopic(topic,in:topicRect)
        if r.channel {
            let width = countWidth
            let rect = NSRect(x:toolbarX(0)+14-width,y:topicY-11,width:width,height:22)
            label(String(names.count),rect,secondary,interfaceFont,center:true)
        }
        if browsing, let context = NSGraphicsContext.current?.cgContext {
            if input.stringValue.isEmpty {
                let hint = NSAttributedString(string:"find a channel or topic",attributes:[.font:interfaceFont,.foregroundColor:secondary,.obliqueness:0.15])
                hint.draw(at:NSPoint(x:input.frame.minX+2,y:composer.midY-hint.size().height/2-1))
            }
            let line = CTLineCreateWithAttributedString(NSAttributedString(string:promptText,attributes:[.font:interfaceFont,.foregroundColor:accent]))
            context.saveGState()
            context.translateBy(x:composer.minX+12,y:composer.midY+floor(CTLineGetImageBounds(line,nil).midY*2)/2)
            context.scaleBy(x:1,y:-1)
            context.textMatrix = .identity
            context.textPosition = .zero
            CTLineDraw(line,context)
            context.restoreGState()
        } else {
            text(promptText,composer.minX+12,composer.midY-1,input.frame.minX-composer.minX-18,accent)
        }
    }
}
