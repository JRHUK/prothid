import AppKit
import Sparkle

extension Desk {
    var rejoinTitle:String { IRC.rejoinEnabled ? "Disable Channel Rejoin" : "Enable Channel Rejoin" }
    var favoritesKey:String { "favorites." + client.host.lowercased() }
    func showMenu(_ name:String,_ x:CGFloat,_ y:CGFloat) {
        var menu:NSMenu?
        switch name {
        case "Favorites":
            let m = NSMenu()
            let saved = UserDefaults.standard.stringArray(forKey:favoritesKey) ?? []
            let item = m.addItem(withTitle:saved.contains(client.current.name) ? "Remove Current Channel" : "Add Current Channel",action:#selector(favorite(_:)),keyEquivalent:"")
            item.target = self
            m.autoenablesItems = false
            item.isEnabled = client.current.channel
            for channel in saved {
                let entry = m.addItem(withTitle:channel,action:#selector(favorite(_:)),keyEquivalent:"")
                entry.target = self
                entry.representedObject = channel
            }
            menu = m
        default:
            menu = NSApp.mainMenu?.item(withTitle:name)?.submenu?.copy() as? NSMenu
            if welcoming,let menu {
                let available = ["Quick Connect","Add Server…","Appearance…","Desktop icon…","Timestamps",rejoinTitle,"Check for Updates…",delegate.updateToggleTitle]
                for item in menu.items where !available.contains(item.title) { menu.removeItem(item) }
            }
        }
        if let menu { dropdown.present(menu,on:self,x:x,y:y) }
    }
    @objc func favorite(_ item:NSMenuItem) {
        if let channel = item.representedObject as? String { client.input("/join " + channel); return }
        guard client.current.channel else { return }
        var saved = UserDefaults.standard.stringArray(forKey:favoritesKey) ?? []
        let channel = client.current.name
        if saved.contains(channel) { saved.removeAll { $0 == channel } }
        else { saved.append(channel) }
        UserDefaults.standard.set(saved,forKey:favoritesKey)
    }
    func quickConnect() {
        let saved = ServerProfile.saved
        guard !saved.isEmpty else { connect(); return }
        let menu = NSMenu()
        for profile in saved {
            let item = menu.addItem(withTitle:profile.title,action:#selector(connectSaved(_:)),keyEquivalent:"")
            item.target = self
            item.representedObject = profile
            item.image = NSImage(systemSymbolName:profile.tls ? "lock" : "lock.open",accessibilityDescription:profile.tls ? "TLS" : "Unencrypted")
        }
        menu.addItem(withTitle:"Manage Servers…",action:#selector(command(_:)),keyEquivalent:"").target = self
        guard let logo = keys.first(where:{ $0.icon == "logo" || $0.icon == "saved" }) else { connect(); return }
        let top = logo.frame.maxY+5
        let height = CGFloat(menu.items.count)*24+8
        let above = welcoming && top+height > bounds.height
        dropdown.present(menu,on:self,x:logo.frame.minX,y:above ? max(48,logo.frame.minY-5-height) : top)
    }
    @objc private func connectSaved(_ item:NSMenuItem) {
        if let profile = item.representedObject as? ServerProfile { joinServer(profile) }
    }
    private func joinServer(_ profile:ServerProfile) {
        addServer(profile.host,profile.port,profile.tls,profile.nick,profile.channel)
    }
    func connect(current:Bool = false) {
        let initial:ServerProfile
        if current && client.port != 0 {
            initial = ServerProfile(host:client.host,port:client.port,nick:client.nick,channel:client.current.channel ? client.current.name : "",tls:client.usesTLS,name:"")
        } else {
            initial = ServerProfile(host:preferences.string(forKey:"Server") ?? "irc.libera.chat",
                                    port:UInt16(preferences.string(forKey:"Port") ?? "") ?? 6697,
                                    nick:IRC.defaultNickname,
                                    channel:"",
                                    tls:preferences.object(forKey:"lastServerTLS") as? Bool ?? true,name:"")
        }
        var profileForDialog = initial
        if welcoming, let endpoint = launchEndpoint {
            profileForDialog = ServerProfile(host:endpoint.host,port:endpoint.port,nick:initial.nick,channel:"",tls:endpoint.tls,name:"")
        }
        let dialog = ConnectionPanel(initial:profileForDialog)
        defer { refreshSavedServers(); focus() }
        guard dialog.run(over:window,check:ServerProfile.error) != nil,let profile = dialog.profile else { return }
        for (key,value) in zip(["Server","Port","Nickname"],profile.fields) { preferences.set(value,forKey:key) }
        preferences.set(profile.tls,forKey:"lastServerTLS")
        joinServer(profile)
    }
    func prompt(_ join:Bool,nick:Bool = false) {
        guard !welcoming else { connect(); return }
        let dialog = PromptPanel(join ? "Join a channel" : nick ? "Change nickname" : "Private conversation",
                                 action:join ? "Join" : nick ? "Change" : "Query",
                                 rows:[(join ? "Channel" : "Nickname",nick ? client.nick : "")])
        defer { focus() }
        guard let values = dialog.run(over:window,check:{ v in
            IRC.valid(v[0]) ? nil : "Enter a valid name without spaces."
        }) else { return }
        let name = values[0]
        client.input((join ? "/join " : nick ? "/nick " : "/query ") + (join && !Room(name).channel ? "#" : "") + name)
    }
    func popup(_ titles:[String],_ action:Selector,_ x:CGFloat,_ y:CGFloat,checked:Int? = nil,alignRight:Bool = false) {
        let m = NSMenu()
        for (i,t) in titles.enumerated() {
            let item = m.addItem(withTitle:t,action:action,keyEquivalent:"")
            item.target = self; item.tag = i
            if i == checked { item.state = .on }
            if action == #selector(pick(_:)) {
                item.image = colourChip(i)
            }
        }
        dropdown.present(m,on:self,x:x,y:y,alignRight:alignRight)
    }
    func windows(_ x:CGFloat = 150) { popup(client.rooms.map(\.name),#selector(go(_:)),x,82) }
    func colors() {
        if settings == nil { settings = AppearancePanel(self) }
        guard let settings, let window else { return }
        settings.sync()
        settings.place(over:window)
        if settings.parent == nil { window.addChildWindow(settings,ordered:.above) }
        settings.makeKeyAndOrderFront(nil)
    }
    func paletteMenu(_ x:CGFloat = 258) {
        popup(inkNames,#selector(pick(_:)),x,82)
    }
    @objc func pick(_ sender:NSMenuItem) { insert(String(format:"␃%02d",sender.tag)) }
    @objc func go(_ sender:NSMenuItem) {
        if client.rooms.indices.contains(sender.tag) { show(client.rooms[sender.tag]) }
        focus()
    }
    @objc func command(_ sender:NSMenuItem) {
        switch sender.title {
        case "Enable Channel Rejoin", "Disable Channel Rejoin":
            let item = NSApp.mainMenu?.item(withTitle:"Tools")?.submenu?.item(withTitle:rejoinTitle)
            IRC.rejoinEnabled.toggle()
            item?.title = rejoinTitle
            for server in servers { server.updateRejoinPreference() }
        case "Server Tree": toggleTree()
        case "Maximize or Restore": zoomPane()
        case "Send Message": submit()
        case "Connect…", "Add Server…", "Manage Servers…": connect()
        case "Quick Connect": quickConnect()
        case "Save Current Server…": connect(current:true)
        case "Close Server": closeServer()
        case "Disconnect": client.disconnect()
        case "Channel List": openList()
        case "Join Channel…": prompt(true)
        case "New Query…": prompt(false)
        case "Change Nickname…": prompt(false,nick:true)
        case "Close Conversation": client.close()
        case "Next": step(1)
        case "Previous": step(-1)
        case "Windows": windows()
        case "Appearance…": colors()
        case "Desktop icon…": IconPanel().run(over:window)
        case "Timestamps": toggleTime()
        case "Clear": client.input("/clear")
        case "Bold": insert("␂")
        case "Underline": insert("␟")
        case "Colour": paletteMenu()
        case "Reset Formatting": insert("␏")
        case "Check for Updates…": delegate.checkForUpdates()
        case "Disable Automatic Updates", "Enable Automatic Updates": delegate.toggleUpdates()
        case "IRC Commands": client.input("/help")
        default: break
        }
    }
    func menu() -> NSMenu {
        let main = NSMenu()
        func add(_ name:String,_ entries:[(String,String,Selector?)]) {
            let m = NSMenu(title:name)
            main.addItem(withTitle:name,action:nil,keyEquivalent:"").submenu = m
            for (title,key,sel) in entries {
                let item = m.addItem(withTitle:title,action:sel ?? #selector(command(_:)),keyEquivalent:key)
                if sel == nil { item.target = self }
            }
        }
        add("Prothid",[("About Prothid","",#selector(NSApplication.orderFrontStandardAboutPanel(_:))),("Check for Updates…","",nil),("Hide Prothid","h",#selector(NSApplication.hide(_:))),("Quit Prothid","q",#selector(NSApplication.terminate(_:)))])
        add("File",[("Quick Connect","d",nil),("Add Server…","k",nil),("Save Current Server…","",nil),("Disconnect","",nil),("Close Server","",nil),("Join Channel…","j",nil),("New Query…","n",nil),("Change Nickname…","",nil),("Close Conversation","w",nil)])
        add("Edit",[("Undo","z",Selector(("undo:"))),("Redo","Z",Selector(("redo:"))),("Cut","x",#selector(NSText.cut(_:))),("Copy","c",#selector(NSText.copy(_:))),("Paste","v",#selector(NSText.paste(_:))),("Select All","a",#selector(NSText.selectAll(_:))),("Clear","l",nil)])
        add("Tools",[("Appearance…","",nil),("Desktop icon…","",nil),(rejoinTitle,"",nil),("Bold","b",nil),("Underline","u",nil),("Colour","K",nil),("Reset Formatting","r",nil)])
        add("View",[("Appearance…","t",nil),("Timestamps","",nil),("Server Tree","T",nil)])
        add("Commands",[("Channel List","L",nil),("Join Channel…","",nil),("New Query…","",nil),("Change Nickname…","",nil),("Send Message","",nil),("IRC Commands","",nil)])
        add("Window",[("Maximize or Restore","",nil),("Windows","0",nil),("Previous","[",nil),("Next","]",nil)])
        add("Help",[("Check for Updates…","",nil),(delegate.updateToggleTitle,"",nil),("IRC Commands","/",nil)])
        return main
    }
}

final class MainWindow:NSWindow {
    override func sendEvent(_ event:NSEvent) {
        if let desk = contentView as? Desk, desk.dropdown.handle(event,in:desk) { return }
        // Handle clicks in the full-size content area before AppKit tracks title-bar drags.
        if event.type == .leftMouseDown, let desk = contentView as? Desk, desk.handleToolbarPress(event) { return }
        if event.type == .keyDown, event.modifierFlags.intersection([.command,.option,.control,.shift]) == .control,
           event.charactersIgnoringModifiers == "k", let desk = contentView as? Desk {
            desk.paletteMenu()
            return
        }
        super.sendEvent(event)
    }
    override func resignKey() {
        (contentView as? Desk)?.dropdown.dismiss()
        super.resignKey()
    }
    override var canBecomeKey:Bool { true }
    override var canBecomeMain:Bool { true }
}

final class App: NSObject,NSApplicationDelegate,NSWindowDelegate,SPUUpdaterDelegate {
    private lazy var updates = SPUStandardUpdaterController(startingUpdater:false,updaterDelegate:self,userDriverDelegate:nil)
    var updateToggleTitle:String {
        updates.updater.automaticallyChecksForUpdates ? "Disable Automatic Updates" : "Enable Automatic Updates"
    }
    func toggleUpdates() {
        let item = NSApp.mainMenu?.item(withTitle:"Help")?.submenu?.item(withTitle:updateToggleTitle)
        let updater = updates.updater
        let enabled = !updater.automaticallyChecksForUpdates
        updater.automaticallyChecksForUpdates = enabled
        updater.automaticallyDownloadsUpdates = enabled
        item?.title = updateToggleTitle
    }
    func checkForUpdates() {
        if updates.updater.canCheckForUpdates { updates.checkForUpdates(nil) }
    }
    func updater(_ updater:SPUUpdater,willInstallUpdateOnQuit item:SUAppcastItem,immediateInstallationBlock: @escaping () -> Void) -> Bool {
        if let desk = window.contentView as? Desk {
            desk.readyVersion = item.displayVersionString
            desk.updateLayout()
        }
        return false
    }

    private lazy var editor:ChatText = {
        let e = ChatText()
        e.isFieldEditor = true
        e.isRichText = false
        return e
    }()
    func windowWillReturnFieldEditor(_ sender:NSWindow,to client:Any?) -> Any? {
        client is ChatField ? editor : nil
    }
    var window:NSWindow!
    func applicationDidFinishLaunching(_ notification:Notification) {
        NSApp.applicationIconImage = DesktopIcon.image(DesktopIcon.selected)
        let area = NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1440,height:900)
        let frame = NSRect(x:0,y:0,width:min(1536,area.width-32),height:min(998,area.height-32))
        let desk = Desk(frame:frame)
        window = MainWindow(contentRect:frame,styleMask:[.titled,.fullSizeContentView,.resizable,.closable,.miniaturizable],backing:.buffered,defer:false)
        let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String
        window.title = "Prothid" + (version.map { " " + $0 } ?? "") + " — Internet Relay Chat"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.toolbarStyle = .unified
        window.toolbar = NSToolbar(identifier:"Prothid")
        window.toolbar?.displayMode = .iconOnly
        window.titlebarSeparatorStyle = .none
        window.appearance = NSAppearance(named:.darkAqua)
        window.backgroundColor = shell
        window.animationBehavior = .none
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width:690,height:375)
        window.delegate = self
        window.contentView = desk
        window.acceptsMouseMovedEvents = true
        window.setFrameOrigin(NSPoint(x:floor(area.midX-frame.width/2),y:floor(area.midY-frame.height/2)))
        window.makeKeyAndOrderFront(nil)
        updates.startUpdater()
        if updates.updater.automaticallyChecksForUpdates {
            updates.updater.checkForUpdatesInBackground()
        }
        NSApp.mainMenu = desk.menu()
        NSApp.activate(ignoringOtherApps:true)
        desk.focus()
    }
    func windowDidUpdate(_ notification:Notification) {
        (window.contentView as? Desk)?.alignWindowButtons()
    }
    func windowWillClose(_ notification:Notification) { (window.contentView as? Desk)?.settings?.close() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { true }
}
let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
