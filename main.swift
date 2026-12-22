import AppKit
import Sparkle

extension Desk {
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
    func connect() {
        let keys = ["Server","Port","Nickname","Channel"]
        let initial = ["irc.libera.chat","6697","guest"+String(Int.random(in:1000...9999)),""]
        let rows = keys.enumerated().map { ($1,preferences.string(forKey:$1) ?? initial[$0]) }
        let dialog = PromptPanel("Connect to IRC",action:"Connect",rows:rows,connection:true)
        defer { focus() }
        guard let values = dialog.run(over:window,check:{ v in
            guard IRC.valid(v[0]) else { return "Enter a server name without spaces." }
            guard let port = UInt16(v[1]),port > 0 else { return "Enter a port between 1 and 65535." }
            guard IRC.valid(v[2]) else { return "Enter a nickname without spaces." }
            guard v[3].isEmpty || (IRC.valid(v[3]) && Room(v[3]).channel) else { return "Start the channel with # or leave it blank." }
            return nil
        }),let port = UInt16(values[1]) else { return }
        for (key,value) in zip(keys,values) { preferences.set(value,forKey:key) }
        client.connect(values[0],port:port,tls:dialog.tls.state == .on,name:values[2],join:values[3])
        history.removeAll(); cursor = 0; draft = ""; input.stringValue = ""
    }
    func prompt(_ join:Bool,nick:Bool = false) {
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
    func popup(_ titles:[String],_ action:Selector,_ x:CGFloat,_ y:CGFloat,checked:Int? = nil) {
        let m = NSMenu()
        for (i,t) in titles.enumerated() {
            let item = m.addItem(withTitle:t,action:action,keyEquivalent:"")
            item.target = self; item.tag = i
            if i == checked { item.state = .on }
            if action == #selector(pick(_:)) {
                item.image = colourChip(i)
            }
        }
        dropdown.present(m,on:self,x:x,y:y)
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
        case "Server Tree": toggleTree()
        case "Maximize or Restore": zoomPane()
        case "Send Message": submit()
        case "Connect…": connect()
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
        add("File",[("Connect…","k",nil),("Disconnect","",nil),("Join Channel…","j",nil),("New Query…","n",nil),("Change Nickname…","",nil),("Close Conversation","w",nil)])
        add("Edit",[("Undo","z",Selector(("undo:"))),("Redo","Z",Selector(("redo:"))),("Cut","x",#selector(NSText.cut(_:))),("Copy","c",#selector(NSText.copy(_:))),("Paste","v",#selector(NSText.paste(_:))),("Select All","a",#selector(NSText.selectAll(_:))),("Clear","l",nil)])
        add("Tools",[("Appearance…","",nil),("Bold","b",nil),("Underline","u",nil),("Colour","K",nil),("Reset Formatting","r",nil)])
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
