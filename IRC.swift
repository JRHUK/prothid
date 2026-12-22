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
    name.lowercased().replacingOccurrences(of: "[", with: "{").replacingOccurrences(of: "]", with: "}").replacingOccurrences(of: "\\", with: "|").replacingOccurrences(of: "^", with: "~")
}

struct ChannelEntry {
    let name:String
    let users:Int
    var topic:String
}

final class IRC {
    private(set) var directory = Room("Channels List")
    private(set) var channels = [ChannelEntry]()
    private var listTimeout:DispatchWorkItem?
    private(set) var listing = false
    private(set) var listVersion = 0

    func requestList(_ argument:String = "") {
        guard demo || online else { log("*** Connect to a server first.",4); return }
        if !rooms.contains(where:{ $0 === directory }) { rooms.append(directory) }
        select(directory)
        guard !listing else { return }
        channels.removeAll(keepingCapacity:true)
        listVersion &+= 1
        directory.topic = "Fetching channels…"
        listing = true
        if demo {
            channels = demoChannels()
            if !argument.isEmpty {
                let requested = Set(argument.split(separator:",").map { fold(String($0)) })
                channels.removeAll { !requested.contains(fold($0.name)) }
            }
            finishList()
        } else if !send(argument.isEmpty ? "LIST" : "LIST " + argument) {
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
    var host = "RetroNet"
    var state = "Demo"
    var changed: () -> Void = {}
    var demo: Bool { state == "Demo" }
    var online: Bool { state == "Connected" }
    var status: Room { rooms[0] }
    private var socket: NWConnection?
    private var incoming = Data()
    private var autojoin = ""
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
        if current !== r { r.unread = true; if color == 4 { r.mentioned = true } }
        changed()
    }
    func remove(_ r: Room) {
        guard r !== status else { return }
        rooms.removeAll { $0 === r }
        select(current === r ? rooms.last! : current)
    }
    func close() {
        if current.channel && online { send("PART " + current.name) }
        remove(current)
    }
    func disconnect(_ reason: String = "Disconnected") {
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
        directory = Room("Channels List")
        listTimeout?.cancel()
        listTimeout = nil
        listing = false
        channels.removeAll()
        listVersion &+= 1
        rooms = [Room("Status")]
        current = status
        host = server
        nick = name
        autojoin = join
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
                while let end = self.incoming.firstIndex(of: 10) {
                    let bytes = self.incoming[..<end]
                    if bytes.count <= 8192 {
                        self.parse(String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .newlines))
                    }
                    self.incoming.removeSubrange(...end)
                }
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
    func input(_ s: String) {
        guard !s.isEmpty else { return }
        let parts = s.split(separator: " ", maxSplits: 1).map(String.init)
        guard let first = parts.first else { return }
        let cmd = s.hasPrefix("/") ? first.lowercased() : ""
        let arg = parts.count > 1 ? parts[1] : ""
        switch cmd {
        case "/server", "/connect":
            guard let endpoint = Self.endpoint(arg) else {
                log("*** Usage: /server host [port]   Use +port for TLS. Default: 6697 (TLS).", 4)
                return
            }
            let name = demo && nick == "guest" ? UserDefaults.standard.string(forKey:"Nickname") ?? "guest" : nick
            connect(endpoint.host, port:endpoint.port, tls:endpoint.tls, name:name, join:"")
        case "/clear": current.lines.removeAll(); current.generation &+= 1; changed()
        case "/close", "/part": close()
        case "/quit", "/disconnect": disconnect()
        case "/help": log("*** /server host [port]   /join #channel   /nick name   /query nick   /msg nick text   /me action   /whois nick   /list   /topic [#channel] text   /title text   /cs command   /away [reason]   /part   /clear   /quit", 2)
        case "/join", "/j":
            guard Self.valid(arg), Room(arg).channel else { log("*** Usage: /join #channel", 4); return }
            if let existing = find(arg) { select(existing); return }
            if demo {
                let topic = demoChannels().first { fold($0.name) == fold(arg) }?.topic
                let r = room(arg)
                r.put(nick)
                select(r)
                log("*** Now talking in " + arg, 3)
                if let topic { topicChanged(arg,topic) }
            }
            else { send("JOIN " + arg) }
        case "/nick":
            guard Self.valid(arg) else { log("*** Usage: /nick name", 4); return }
            if demo { rename(nick, arg) } else { send("NICK " + arg) }
        case "/cs", "/chanserv":
            guard !arg.isEmpty else { log("*** Usage: /cs command [arguments]",4); return }
            if demo { log("*** ChanServ is available on networks that run channel services.",5) }
            else { send("PRIVMSG ChanServ :" + arg) }
        case "/query", "/msg":
            let a = arg.split(separator: " ", maxSplits: 1).map(String.init)
            guard let n = a.first, Self.valid(n) else { log("*** Usage: /query nickname", 4); return }
            if !demo && !online { log("*** Connect to a server first.", 4); return }
            select(room(n))
            if a.count == 2 { chat(a[1], action: false) }
        case "/topic", "/title":
            let parts = arg.split(separator:" ",maxSplits:1).map(String.init)
            let explicit = parts.first.map { $0.hasPrefix("#") || $0.hasPrefix("&") } ?? false
            let name = explicit ? parts[0] : current.name
            let text = explicit ? (parts.count == 2 ? parts[1] : "") : arg
            guard Room(name).channel, Self.valid(name) else { log("*** Usage: /topic #channel text",4); return }
            if demo {
                guard let r = find(name) else { log("*** Join the channel first.",4); return }
                topicChanged(name,text.isEmpty ? r.topic : text)
            } else { send("TOPIC " + name + (text.isEmpty ? "" : " :" + text)) }
        case "/list": requestList(arg)
        case "/whois", "/names", "/away", "/mode":
            send(first.dropFirst().uppercased() + (cmd == "/away" && !arg.isEmpty ? " :" : " ") + arg)
        case "/me", "": chat(cmd.isEmpty ? s : arg, action: !cmd.isEmpty)
        default: log("*** Unknown command. Type /help for commands.", 4)
        }
    }
    private func chat(_ text: String, action: Bool) {
        guard current !== status && current !== directory else { log("*** Join a channel or open a query first.", 4); return }
        let body = action ? "\u{1}ACTION " + text + "\u{1}" : text
        if demo || send("PRIVMSG \(current.name) :\(body)") {
            log(action ? "* \(nick) \(text)" : current.message(nick,text), action ? 6 : 1, ownMessage:!action)
        }
    }
    private func rename(_ old: String, _ new: String) {
        if fold(old) == fold(nick) { nick = new }
        for r in rooms {
            if let u = r.users.removeValue(forKey: fold(old)) {
                r.put(new, prefix: String(u.dropLast(old.count)))
                log("*** \(old) is now known as \(new)", 3, in: r)
            } else if r !== status && fold(r.name) == fold(old) { r.name = new }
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
            if !autojoin.isEmpty { send("JOIN " + autojoin) }
        case "433" where !online:
            nick = String(nick.prefix(20)) + String(Int.random(in: 10...999))
            log("*** Nick in use. Trying " + nick, 4, in: status)
            send("NICK " + nick)
        case "JOIN":
            guard own || find(dest) != nil else { return }
            let r = room(dest)
            r.put(from)
            if own { select(r) }
            log(own ? "*** Now talking in " + dest : "*** \(from) has joined \(dest)", 3, in: r)
        case "353" where a.count >= 4:
            guard let r = find(a[2]) else { return }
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
                directory.topic = "Fetching channels… (channels.count)"
                changed()
            }
        case "323": if listing { finishList() }
        case "331" where a.count >= 2: topicChanged(a[1],"")
        case "332" where a.count >= 3: topicChanged(a[1],body)
        case "TOPIC" where a.count >= 2: topicChanged(dest,body)
        case "PRIVMSG" where a.count >= 2:
            guard Self.valid(from) else { return }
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
