import Foundation
import Network

struct Line {
    var time: String
    var body: String
    var color: Int
    var ownMessage = false
}

final class Room {
    var name: String
    var draft = ""
    var topic = ""
    private(set) var rosterVersion = 0
    var users = [String:String]() { didSet { rosterVersion &+= 1 } }
    var collecting = false
    var mentioned = false
    var unreadCount = 0
    var unread:Bool {
        get { unreadCount > 0 }
        set { unreadCount = newValue ? unreadCount+1 : 0 }
    }
    var lines = [Line]()
    var generation = 0
    var channel: Bool { name.first.map { "#&!+".contains($0) } ?? false }
    init(_ name: String) { self.name = name }
    func message(_ user:String,_ text:String) -> String {
        "<\(user)> \(text)"
    }
    func put(_ user: String, prefix: String = "") {
        users[fold(user)] = prefix + user
    }
}

func fold(_ name: String) -> String {
    if !name.utf8.contains(where:{ $0 >= 91 && $0 <= 94 }) { return name.lowercased() }
    return name.lowercased().replacingOccurrences(of: "[", with: "{").replacingOccurrences(of: "]", with: "}").replacingOccurrences(of: "\\", with: "|").replacingOccurrences(of: "^", with: "~")
}

struct ChannelEntry {
    let name:String
    let users:Int
    var topic:String
}

final class IRC {
    private(set) var directory = Room("Channel List")
    private(set) var channels = [ChannelEntry]()
    private var listTimeout:DispatchWorkItem?
    private(set) var listing = false
    private(set) var listVersion = 0

    func requestList(_ argument:String = "") {
        guard online else { log("*** Connect to a server first.",4); return }
        if !rooms.contains(where:{ $0 === directory }) { rooms.append(directory) }
        select(directory)
        guard !listing else { return }
        channels.removeAll(keepingCapacity:true)
        listVersion &+= 1
        directory.topic = "Fetching channels…"
        listing = true
        if !send(argument.isEmpty ? "LIST" : "LIST " + argument) {
            finishList("Could not request the channel list")
        } else {
            let timer = DispatchWorkItem { [weak self] in self?.finishList("Incomplete list — type /list to retry") }
            listTimeout = timer
            DispatchQueue.main.asyncAfter(deadline:.now()+90,execute:timer)
        }
        changed()
    }
    private func finishList(_ error:String? = nil) {
        listTimeout?.cancel()
        listTimeout = nil
        listing = false
        channels.sort { $0.users == $1.users ? $0.name < $1.name : $0.users > $1.users }
        directory.topic = error ?? "\(channels.count) channels  ·  Double-click to join"
        listVersion &+= 1
        changed()
    }
    private func topicChanged(_ name:String,_ text:String) {
        if let r = find(name) {
            r.topic = text
            let end = text.contains { $0 < " " } ? "\u{f}" : ""
            log(text.isEmpty ? "*** No topic is set" : "*** Topic is '\(text)\(end)'",3,in:r)
        }
        if let i = channels.firstIndex(where:{ $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            channels[i].topic = text
            listVersion &+= 1
            changed()
        }
    }

    var rooms = [Room("Status")]
    var current: Room
    var nick = "guest"
    var host = ""
    var state = "Offline"
    var changed: () -> Void = {}
    var addServer: ((String, UInt16, Bool, String, String) -> Void)?
    var active = true
    var history = [String]()
    var collapsed = Set<String>()
    private(set) var port:UInt16 = 0
    private(set) var usesTLS = false
    var online: Bool { state == "Connected" }
    var status: Room { rooms[0] }
    private var socket: NWConnection?
    private var incoming = Data()
    private var autojoin = ""
    private var channelKey = ""
    private var pendingRejoins = ArraySlice<String>()
    static var rejoinEnabled:Bool {
        get { !UserDefaults.standard.bool(forKey:"disableChannelRejoin") }
        set { UserDefaults.standard.set(!newValue,forKey:"disableChannelRejoin") }
    }
    static var defaultNickname:String {
        let defaults = UserDefaults.standard
        if let nick = defaults.string(forKey:"Nickname"),valid(nick) { return nick }
        let nick = "guest" + String(Int.random(in:1000...9999))
        defaults.set(nick,forKey:"Nickname")
        return nick
    }
    private var rememberedChannels:[String] {
        UserDefaults.standard.stringArray(forKey:channelKey) ?? []
    }
    private func remember(_ name:String,joined:Bool) {
        guard !channelKey.isEmpty, Self.valid(name), Room(name).channel,
              !joined || Self.rejoinEnabled else { return }
        let key = fold(name)
        var saved = rememberedChannels
        if let index = saved.firstIndex(where:{ fold($0) == key }) {
            guard !joined else { return }
            saved.remove(at:index)
        } else {
            guard joined else { return }
            saved.append(name)
        }
        if saved.isEmpty { UserDefaults.standard.removeObject(forKey:channelKey) }
        else { UserDefaults.standard.set(saved,forKey:channelKey) }
    }
    func updateRejoinPreference() {
        pendingRejoins = []
        if online && Self.rejoinEnabled {
            for room in rooms where room.channel { remember(room.name,joined:true) }
        }
    }
    private func joinNextChannel() {
        guard online,let connection = socket else { return }
        while let name = pendingRejoins.popFirst() {
            guard Self.valid(name), Room(name).channel, find(name) == nil else { continue }
            send("JOIN " + name)
            if !pendingRejoins.isEmpty {
                DispatchQueue.main.asyncAfter(deadline:.now()+0.65) { [weak self,weak connection] in
                    guard let self,let connection,self.socket === connection else { return }
                    self.joinNextChannel()
                }
            }
            break
        }
    }
    private var timeout: DispatchWorkItem?
    private let clock: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()
    init() { current = rooms[0] }
    func mentioned(in text:String) -> Bool {
        let target = fold(nick)
        return fold(text).split { !($0.isLetter || $0.isNumber || "-_{}|~\u{60}".contains($0)) }.contains { $0 == target }
    }
    func find(_ name: String) -> Room? {
        rooms.dropFirst().first { fold($0.name) == fold(name) }
    }
    func room(_ name: String) -> Room {
        if let r = find(name) { return r }
        let r = Room(name)
        rooms.append(r)
        return r
    }
    func select(_ r: Room) {
        current = r
        r.mentioned = false
        r.unread = false
        changed()
    }
    func log(_ text: String, _ color: Int = 1, in target: Room? = nil, time: String? = nil, ownMessage:Bool = false) {
        let r = target ?? current
        if r === directory {
            directory.topic = text
            log(text,color,in:status,time:time)
            return
        }
        r.lines.append(Line(time: time ?? clock.string(from: Date()), body: String(text.prefix(4096)), color: color, ownMessage:ownMessage))
        if r.lines.count > 1500 { r.lines.removeFirst(100); r.generation &+= 1 }
        if !active || current !== r { r.unread = true; if color == 4 { r.mentioned = true } }
        changed()
    }
    func remove(_ r: Room) {
        guard r !== status else { return }
        if r.channel { remember(r.name,joined:false) }
        rooms.removeAll { $0 === r }
        select(current === r ? rooms.last! : current)
    }
    func close() {
        if current.channel && online { send("PART " + current.name) }
        remove(current)
    }
    func disconnect(_ reason: String = "Disconnected") {
        pendingRejoins = []
        timeout?.cancel()
        socket?.cancel()
        socket = nil
        if listing { finishList("Disconnected") }
        state = "Offline"
        for r in rooms { r.users.removeAll(); r.collecting = false }
        log("*** " + reason, 4)
    }
    static func valid(_ s: String) -> Bool {
        !s.isEmpty && s.utf8.count <= 128 && !s.hasPrefix(":") && !s.contains { $0.isWhitespace || $0.isNewline || $0 == "\0" || $0 == "," }
    }
    func connect(_ server: String, port: UInt16, tls: Bool, name: String, join: String) {
        guard Self.valid(server), Self.valid(name), let p = NWEndpoint.Port(rawValue: port), port > 0,
              join.isEmpty || (Self.valid(join) && Room(join).channel) else { log("*** Invalid connection settings", 4); return }
        timeout?.cancel()
        socket?.cancel()
        directory = Room("Channel List")
        listTimeout?.cancel()
        listTimeout = nil
        listing = false
        channels.removeAll()
        listVersion &+= 1
        rooms = [Room("Status")]
        current = status
        self.port = port
        usesTLS = tls
        host = server
        nick = name
        autojoin = join
        channelKey = "rejoin.\(tls ? "tls" : "tcp").\(port).\(server.lowercased())/\(fold(name))"
        pendingRejoins = []
        incoming.removeAll()
        state = "Connecting"
        log("*** Connecting to \(host):\(port)" + (tls ? " using TLS" : " without encryption"), 5)
        let c = NWConnection(host: NWEndpoint.Host(host), port: p, using: tls ? .tls : .tcp)
        socket = c
        let timer = DispatchWorkItem { [weak self, weak c] in
            guard let self, let c, self.socket === c, !self.online else { return }
            self.disconnect("Connection timed out")
        }
        timeout = timer
        DispatchQueue.main.asyncAfter(deadline: .now() + 45, execute: timer)
        c.stateUpdateHandler = { [weak self, weak c] value in
            guard let self, let c, self.socket === c else { return }
            switch value {
            case .ready:
                self.state = "Registering"
                self.send("NICK " + self.nick)
                self.send("USER prothid 0 * :Prothid IRC")
                self.read(c)
                self.changed()
            case .failed(let error): self.disconnect(error.localizedDescription)
            case .waiting(let error): self.log("*** " + error.localizedDescription, 4, in: self.status)
            default: break
            }
        }
        c.start(queue: .main)
    }
    private func read(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [weak self, weak c] data, _, done, error in
            guard let self, let c, self.socket === c else { return }
            if let data {
                self.incoming.append(data)
                var start = self.incoming.startIndex
                while let end = self.incoming[start...].firstIndex(of:10) {
                    let bytes = self.incoming[start..<end]
                    if bytes.count <= 8192 {
                        let line = bytes.last == 13 ? bytes.dropLast() : bytes
                        self.parse(String(decoding:line,as:UTF8.self))
                        guard self.socket === c else { return }
                    }
                    start = end+1
                }
                if start > self.incoming.startIndex { self.incoming.removeSubrange(..<start) }
            }
            if done || error != nil || self.incoming.count > 8192 { self.disconnect(error?.localizedDescription ?? "Connection closed") }
            else { self.read(c) }
        }
    }
    @discardableResult private func send(_ s: String) -> Bool {
        guard let c = socket, online || state == "Registering" else { log("*** Connect to a server first.", 4); return false }
        guard s.utf8.count <= 510, !s.contains(where: { $0.isNewline || $0 == "\0" }) else { log("*** Invalid or oversized IRC line (510 bytes maximum).", 4); return false }
        c.send(content: Data((s + "\r\n").utf8), completion: .contentProcessed { [weak self, weak c] e in
            if let e, let self, let c, self.socket === c { self.disconnect(e.localizedDescription) }
        })
        return true
    }
    static func endpoint(_ argument: String) -> (host:String, port:UInt16, tls:Bool)? {
        guard !argument.contains(where: { $0.isNewline || $0 == "\0" }) else { return nil }
        let parts = argument.split(whereSeparator: { $0.isWhitespace })
        guard let first = parts.first, parts.count <= 2 else { return nil }
        let host = String(first)
        guard (valid(host) && host.allSatisfy({ $0.isLetter || $0.isNumber || ".-_".contains($0) })) || IPv6Address(host) != nil else { return nil }
        let value = parts.count == 2 ? parts[1] : "6697"
        let secure = value.first == "+"
        let digits = secure ? value.dropFirst() : value
        guard digits.allSatisfy({ $0.isASCII && $0.isNumber }), let port = UInt16(digits), port > 0 else { return nil }
        return (host,port,secure || port == 6697)
    }
    static func sensitive(_ input: String) -> Bool {
        let words = input.split(maxSplits: 4, whereSeparator: { $0.isWhitespace })
        guard let command = words.first?.lowercased() else { return false }
        if services[command] != nil || ["/oper","/quote","/raw","/auth","/login","/identify","/pass","/register","/privmsg","/notice","/cprivmsg","/cnotice"].contains(command)
            || (["/join","/j"].contains(command) && words.count > 2)
            || (command == "/mode" && words.contains(where: { $0.contains("k") })) || (command == "oper" && words.count >= 3) { return true }
        let offset = ["/msg", "/query"].contains(command) ? 2 : 0
        guard words.count > offset else { return false }
        let verb = words[offset].lowercased()
        if ["register", "auth", "authenticate", "identify", "login", "newpass", "setpass", "pass", "password"].contains(verb) { return true }
        return verb == "set" && words.count > offset + 1 && ["password","pass"].contains(words[offset+1].lowercased())
    }
    func input(_ s: String) {
        guard !s.isEmpty else { return }
        guard !s.contains(where:{ $0.isNewline || $0 == "\0" }) else { log("*** Enter one IRC line at a time.",4); return }
        if !s.hasPrefix("/") && s.drop(while:{ $0.isWhitespace }).first == "/" {
            log("*** Remove the spaces before the command.",4)
            return
        }
        let parts = s.split(separator: " ", maxSplits: 1).map(String.init)
        guard let first = parts.first else { return }
        let cmd = s.hasPrefix("/") ? first.lowercased() : ""
        let arg = parts.count > 1 ? parts[1] : ""
        if !s.hasPrefix("/"), s.split(whereSeparator: { $0.isWhitespace }).first?.lowercased() == "oper", Self.sensitive(s) {
            log("*** Use /oper <name> <password> with a leading slash.", 4)
            return
        }
        if let target = Self.services[cmd] { serviceCommand(target,arg); return }
        switch cmd {
        case "/auth", "/identify", "/login", "/register":
            let verb = cmd == "/register" ? "REGISTER" : "AUTH"
            guard !arg.isEmpty else { log("*** Usage: "+cmd+" <account> <password>",4); return }
            serviceCommand("NickServ",verb+" "+arg)
        case "/oper":
            let fields = arg.split(separator: " ")
            guard fields.count == 2, Self.valid(String(fields[0])), !fields[1].contains(where: { $0.isWhitespace }) else {
                log("*** Usage: /oper <name> <password>", 4)
                return
            }
            guard online else { log("*** Connect to a server first.", 4); return }
            send("OPER \(fields[0]) \(fields[1].first == ":" ? ":" : "")\(fields[1])")
        case "/quote", "/raw":
            let line = arg.drop(while:{ $0 == " " })
            guard !line.isEmpty else { log("*** Usage: /quote command [arguments]",4); return }
            guard online else { log("*** Connect to a server first.",4); return }
            send(String(line))
        case "/server", "/connect":
            let address = arg.hasPrefix("-m ") ? String(arg.dropFirst(3)) : arg
            guard let endpoint = Self.endpoint(address) else {
                log("*** Usage: /server host [port]   Use +port for TLS. Default: 6697 (TLS).", 4)
                return
            }
            let name = host.isEmpty ? Self.defaultNickname : nick
            if let addServer { addServer(endpoint.host,endpoint.port,endpoint.tls,name,"") }
            else { connect(endpoint.host, port:endpoint.port, tls:endpoint.tls, name:name, join:"") }
        case "/clear": current.lines.removeAll(); current.generation &+= 1; changed()
        case "/close": close()
        case "/disconnect": disconnect()
        case "/quit":
            if online { send(arg.isEmpty ? "QUIT" : "QUIT :"+arg) }
            else { disconnect() }
        case "/help", "/commands": commandHelp(arg)
        case "/join", "/j":
            if arg == "0" && online { pendingRejoins = []; send("JOIN 0"); return }
            let fields = arg.split(separator:" ").map(String.init)
            let names = fields.first?.split(separator:",",omittingEmptySubsequences:false).map(String.init) ?? []
            guard !names.isEmpty, fields.count <= 2, names.allSatisfy({ Self.valid($0) && Room($0).channel }) else {
                log("*** Usage: /join #channel[,#channel] [key]",4); return
            }
            if names.count == 1, let existing = find(names[0]) { select(existing); return }
            send("JOIN " + arg)
        case "/nick":
            guard Self.valid(arg) else { log("*** Usage: /nick name", 4); return }
            send("NICK " + arg)
        case "/query", "/msg":
            let a = arg.split(separator: " ", maxSplits: 1).map(String.init)
            guard let n = a.first, Self.valid(n) else { log("*** Usage: /query nickname", 4); return }
            if !online { log("*** Connect to a server first.", 4); return }
            if a.count == 2 && Self.sensitive(a[1]) {
                send("PRIVMSG \(n) :" + a[1])
                return
            }
            select(room(n))
            if a.count == 2 { chat(a[1], action: false) }
        case "/topic", "/title":
            let parts = arg.split(separator:" ",maxSplits:1).map(String.init)
            let explicit = parts.first.map { $0.hasPrefix("#") || $0.hasPrefix("&") } ?? false
            let name = explicit ? parts[0] : current.name
            let text = explicit ? (parts.count == 2 ? parts[1] : "") : arg
            guard Room(name).channel, Self.valid(name) else { log("*** Usage: /topic #channel text",4); return }
            send("TOPIC " + name + (text.isEmpty ? "" : " :" + text))
        case "/list": requestList(arg)
        case "/me", "": chat(cmd.isEmpty ? s : arg, action: !cmd.isEmpty)
        default: serverCommand(cmd,arg)
        }
    }
    private func chat(_ text: String, action: Bool) {
        guard current !== status && current !== directory else { log("*** Join a channel or open a query first.", 4); return }
        let body = action ? "\u{1}ACTION " + text + "\u{1}" : text
        if send("PRIVMSG \(current.name) :\(body)") {
            if !action && Self.sensitive(text) { return }
            log(action ? "* \(nick) \(text)" : current.message(nick,text), action ? 6 : 1, ownMessage:!action)
        }
    }
    private func rename(_ old: String, _ new: String) {
        if fold(old) == fold(nick) { nick = new }
        let oldKey = fold(old)
        for r in rooms {
            if let u = r.users.removeValue(forKey:oldKey) {
                r.put(new, prefix: String(u.dropLast(old.count)))
                log("*** \(old) is now known as \(new)", 3, in: r)
            } else if r !== status && fold(r.name) == oldKey { r.name = new }
        }
        changed()
    }
    func parse(_ raw: String) {
        var line = raw[...]
        func word() -> String {
            let token = line.prefix { $0 != " " }
            line = line.dropFirst(token.count).drop { $0 == " " }
            return String(token)
        }
        if line.first == "@" { _ = word() }
        let prefix = line.first == ":" ? String(word().dropFirst()) : ""
        let from = String(prefix.prefix { $0 != "!" })
        let cmd = word().uppercased()
        var a = [String]()
        while !line.isEmpty {
            if line.first == ":" { a.append(String(line.dropFirst())); break }
            a.append(word())
        }
        guard let dest = a.first, let body = a.last else { return }
        let own = fold(from) == fold(nick)
        switch cmd {
        case "PING": send("PONG :" + body)
        case "001":
            timeout?.cancel()
            state = "Connected"
            nick = dest
            log("*** " + body, 5, in: status)
            var channels = autojoin.isEmpty ? [] : [autojoin]
            if Self.rejoinEnabled {
                let explicit = fold(autojoin)
                channels += rememberedChannels.filter { fold($0) != explicit }
            }
            pendingRejoins = channels[...]
            joinNextChannel()
        case "381": log("*** " + body, 3)
        case "433" where !online:
            nick = String(nick.prefix(20)) + String(Int.random(in: 10...999))
            log("*** Nick in use. Trying " + nick, 4, in: status)
            send("NICK " + nick)
        case "JOIN":
            guard own || find(dest) != nil else { return }
            let r = room(dest)
            r.put(from)
            if own {
                remember(dest,joined:true)
                select(r)
            }
            log(own ? "*** Now talking in " + dest : "*** \(from) has joined \(dest)", 3, in: r)
        case "353" where a.count >= 4:
            guard let r = find(a[2]) else { log("*** " + a[2] + " " + body, 5); return }
            if !r.collecting { r.users.removeAll(); r.collecting = true }
            for u in body.split(separator: " ") {
                let p = u.prefix { "~&@%+".contains($0) }
                r.put(String(u.dropFirst(p.count)), prefix: String(p))
            }
            changed()
        case "366" where a.count >= 2: find(a[1])?.collecting = false
        case "321": break
        case "322":
            guard listing, a.count >= 3, Self.valid(a[1]), Room(a[1]).channel,
                  let users = Int(a[2]), users >= 0, channels.count < 100_000 else { return }
            channels.append(ChannelEntry(name:a[1],users:users,topic:a.count > 3 ? body : ""))
            if channels.count % 500 == 0 {
                directory.topic = "Fetching channels… \(channels.count)"
                changed()
            }
        case "323": if listing { finishList() }
        case "331" where a.count >= 2: topicChanged(a[1],"")
        case "332" where a.count >= 3: topicChanged(a[1],body)
        case "TOPIC" where a.count >= 2: topicChanged(dest,body)
        case "PRIVMSG" where a.count >= 2:
            guard Self.valid(from) else { return }
            if own && Self.sensitive(body) { return }
            let direct = fold(dest) == fold(nick)
            if direct && find(from) == nil && rooms.count >= 100 { return }
            guard let r = direct ? room(from) : find(dest) else { return }
            if body.hasPrefix("\u{1}ACTION "), body.last == "\u{1}" {
                log("* \(from) " + body.dropFirst(8).dropLast(), 6, in: r)
            } else if body.first != "\u{1}" {
                log(r.message(from,body), mentioned(in:body) ? 4 : 1, in: r)
            }
        case "NICK": rename(from, body)
        case "PART", "KICK", "QUIT":
            guard cmd != "KICK" || a.count >= 2 else { return }
            let who = cmd == "KICK" ? a[1] : from
            let reason = a.count > (cmd == "KICK" ? 2 : cmd == "QUIT" ? 0 : 1) && !body.isEmpty ? " (\(body))" : ""
            for r in rooms where r !== status && (cmd == "QUIT" ? r.users[fold(who)] != nil : fold(r.name) == fold(dest)) {
                r.users.removeValue(forKey:fold(who))
                let description = switch cmd {
                case "KICK": "\(who) was kicked from \(dest) by \(from)"
                case "QUIT": "\(who) has quit"
                default: "\(who) has left \(dest)"
                }
                let leaving = fold(who) == fold(nick) && cmd != "QUIT"
                if leaving { remove(r) }
                log("*** " + description + reason,cmd == "KICK" ? 4 : 3,in:leaving ? status : r)
            }
        case "MODE" where find(dest) != nil:
            send("NAMES " + dest)
            log("*** \(from) sets mode " + a.dropFirst().joined(separator: " "), 3, in: find(dest))
        case "NOTICE": log("*** -\(from)- " + body, 5, in: find(dest) ?? current)
        case "ERROR": disconnect(body)
        default:
            let error = (Int(cmd) ?? 0) >= 400
            if error && listing && (a.contains("LIST") || ["263","416"].contains(cmd)) { finishList(body) }
            log("*** " + a.dropFirst(a.count > 1 ? 1 : 0).joined(separator: " "), error ? 4 : 5, in: error ? current : status)
        }
    }
}

extension IRC {
    private static let services = [
        "/nickserv":"NickServ", "/ns":"NickServ", "/authserv":"NickServ", "/as":"NickServ",
        "/chanserv":"ChanServ", "/cs":"ChanServ", "/opserv":"OpServ", "/os":"OpServ",
        "/hostserv":"HostServ", "/hs":"HostServ", "/helpserv":"HelpServ",
        "/regserv":"RegServ", "/rs":"RegServ", "/global":"Global",
        "/idlerpg":"IdleRPG", "/irpg":"IdleRPG"
    ]
    private static let native: Set<String> = [
        "ADMIN","ASLL","CAP","CLEARMODE","DIE","GET","GLINE","HASH","INFO","ISON",
        "JUPE","LINKS","LUSERS","MAP","MOTD","OPMODE","PRIVS","PROTO","REHASH",
        "RESET","RESTART","RPING","SET","SETTIME","SILENCE","STATS","TIME","TRACE",
        "UPING","USERHOST","USERIP","VERSION","WHO","WHOIS","WHOWAS","XQUERY"
    ]
    private static let aliases = ["/ircconnect":"CONNECT", "/ircclose":"CLOSE", "/irchelp":"HELP"]
    private static let modes = ["/op":"+o","/deop":"-o","/voice":"+v","/devoice":"-v","/ban":"+b","/unban":"-b"]
    private static let trailing = [
        "PRIVMSG":1,"NOTICE":1,"CNOTICE":2,"CPRIVMSG":2,"KILL":1,"SQUIT":1,
        "WALLCHOPS":1,"WALLVOICES":1,"WALLOPS":0,"WALLUSERS":0,"AWAY":0
    ]

    private func commandHelp(_ topic: String) {
        let key = topic.lowercased().trimmingCharacters(in: CharacterSet(charactersIn:" /"))
        if let service = Self.services["/"+key] {
            input("/"+service.lowercased()+" HELP")
            return
        }
        let groups = [
            ("chat", "/server host [port]  /connect  /disconnect  /quit [reason]  /nick name  /away [reason]  /query nick  /msg nick text  /notice nick text  /me action  /clear  /close"),
            ("channels", "/list  /join #channel [key]  /part [#channel] [reason]  /names  /topic [#channel] [text]  /mode  /umode  /invite nick [#channel]  /kick [#channel] nick [reason]  /op  /deop  /voice  /devoice  /ban  /unban"),
            ("services", "/ns REGISTER account password  /ns AUTH account password  /cs HELP  /os HELP  /hostserv HELP  /helpserv HELP  /regserv HELP  /global HELP  /idlerpg HELP"),
            ("operator", "/oper name password  /ircconnect  /ircclose  /rehash  /privs  /opmode  /clearmode  /gline  /jupe  /kill  /squit  /restart  /die  (requires server permissions)"),
            ("server", (Self.native.union(Self.trailing.keys).union(["PING","PONG"])).sorted().map { "/"+$0.lowercased() }.joined(separator:"  ")),
            ("raw", "/irchelp [command]  /quote command [arguments]  /raw command [arguments]  — one IRC line at a time")
        ]
        let selected = groups.filter { key.isEmpty || $0.0 == key || $0.1.split(separator:" ").contains(Substring("/"+key)) }
        if selected.isEmpty { log("*** Try /irchelp command or /help services.", 4); return }
        for (group,text) in selected { log("*** " + group.capitalized + "  " + text, 2) }
    }

    private func serviceCommand(_ service: String, _ argument: String) {
        guard online else { log("*** Connect to a server first.", 4); return }
        let body = argument.isEmpty ? "HELP" : argument
        var target = service
        if service == "NickServ", Self.sensitive(body) {
            guard ["127.0.0.1","localhost","::1"].contains(host.lowercased()) else {
                log("*** Use /msg NickServ@<services-host> with the exact address shown in your network welcome.", 4)
                return
            }
            target += "@services.prothid.test"
        }
        send("PRIVMSG " + target + " :" + body)
    }

    private func serverCommand(_ cmd: String, _ arg: String) {
        let verb = String(cmd.dropFirst()).uppercased()
        let fields = arg.split(separator:" ",maxSplits:2).map(String.init)
        let explicit = fields.first.map { Room($0).channel } ?? false
        let channel = explicit ? fields[0] : current.name
        let rest = explicit ? String(arg.dropFirst(channel.count)).trimmingCharacters(in:.whitespaces) : arg
        func line(_ name: String, _ parameters: String) {
            send(name + (parameters.isEmpty ? "" : " " + parameters))
        }
        if let name = Self.aliases[cmd] { line(name,arg); return }
        if Self.native.contains(verb) { line(verb,arg); return }
        if let count = Self.trailing[verb] {
            let words = arg.split(separator:" ",maxSplits:count).map(String.init)
            if words.count > count {
                let body = words[count]
                let joined = words.prefix(count) + [(body.hasPrefix(":") ? "" : ":") + body]
                line(verb,joined.joined(separator:" "))
            } else { line(verb,arg) }
            return
        }
        if let mode = Self.modes[cmd] {
            guard Room(channel).channel, !rest.isEmpty || cmd == "/ban" else {
                log("*** Usage: " + cmd + " [#channel] nick-or-mask",4); return
            }
            let targets = rest.split(separator:" ")
            let flags = String(mode.prefix(1)) + String(repeating:String(mode.suffix(1)),count:max(1,targets.count))
            line("MODE",channel+" "+flags+(rest.isEmpty ? "" : " "+rest))
            return
        }
        switch cmd {
        case "/mode", "/names":
            if current.channel && (arg.isEmpty || (cmd == "/mode" && (arg.hasPrefix("+") || arg.hasPrefix("-")))) {
                line(verb,current.name + (arg.isEmpty ? "" : " "+arg))
            } else { line(verb,arg) }
        case "/umode": line("MODE",nick+(arg.isEmpty ? "" : " "+arg))
        case "/invite":
            let dest = fields.count > 1 ? fields[1] : current.name
            guard let who = fields.first, Room(dest).channel else { log("*** Usage: /invite nick [#channel]",4); return }
            line("INVITE",who+" "+dest)
        case "/kick":
            let args = rest.split(separator:" ",maxSplits:1)
            guard Room(channel).channel, let who = args.first else { log("*** Usage: /kick [#channel] nick [reason]",4); return }
            line("KICK",channel+" "+who+(args.count > 1 ? " :"+args[1] : ""))
        case "/part", "/leave":
            guard Room(channel).channel else { log("*** Usage: /part [#channel] [reason]",4); return }
            line("PART",channel+(rest.isEmpty ? "" : " :"+rest))
        case "/ping","/pong": line(verb,arg.isEmpty ? host : arg)
        default: log("*** Unknown command. Type /help for commands or /quote for a server command.",4)
        }
    }
}
