import Foundation

extension IRC {
    func demoChannels() -> [ChannelEntry] {
        var entries = rooms.filter(\.channel).map { ChannelEntry(name:$0.name,users:$0.users.count,topic:$0.topic) }
        for (name,count,topic) in [
            ("#radio",126,"\u{3}08,02 ON AIR \u{f}  \u{3}04RetroNet FM\u{f}  |  Requests open"),
            ("#games",85,"\u{3}00,04 LAN PARTY \u{f}  Quake III Arena  ·  \u{3}03Friday 21:00"),
            ("#help",61,"\u{3}00,03 Help desk \u{f}  Ask a question and stick around"),
            ("#pixelart",43,"\u{3}04■\u{3}07■\u{3}08■\u{3}09■\u{3}11■\u{3}12■\u{3}13■\u{f}  16 colours, 32 pixels  |  \u{2}Weekly challenge"),
            ("#linux",36,"\u{3}09,01 root@localhost:~$ \u{f}  Welcome to the shell"),
            ("#trivia",22,"\u{3}08,06 TRIVIA \u{f}  Tonight’s round is \u{3}12arcade classics"),
            ("#demoscene",17,"\u{3}11,01 64k \u{f}  Code, art and music"),
            ("#vinyl",9,"\u{3}06Now spinning\u{f}  ·  Boards of Canada")
        ] where find(name) == nil { entries.append(ChannelEntry(name:name,users:count,topic:topic)) }
        return entries
    }
    func loadDemo() {
        log("*** Prothid offline demo. Choose Connect to join a real IRC network.", 5)
        log("*** Network: RetroNet   Nickname: guest", 5)
        log("*** /server host [port] connects to IRC.", 3)
        log("*** /join #channel opens a channel.", 3)
        log("*** /help lists available commands.", 3)
        let main = room("#afterhours")
        let mac = room("#macintosh")
        let chip = room("#chiptunes")
        let pm = room("pixel")
        mac.topic = "Classic Macs, PowerPC and everything in between"
        chip.topic = "Four channels ought to be enough for anybody"
        for r in [mac,chip] {
            for u in ["guest","pixel","byte","nova","milo"] { r.put(u) }
            log("*** Now talking in " + r.name, 3, in: r, time:"21:01:00")
        }
        log("<byte> still running OS 9 on my iBook :)", in:mac,time:"21:02:00")
        log("<nova> anyone else here using FastTracker II?", in:chip,time:"21:03:00")
        log("<pixel> hey! meet you in #afterhours", in:pm,time:"21:03:00")
        main.topic = "\u{3}08,02 AFTERHOURS \u{f}  \u{3}12Late nights & dial-up lights\u{f}  |  \u{3}06est. 1999\u{f}  |  Be excellent to each other"
        for u in "@pixel @zero +cassette +nova +wisp acidburn amber byte ctrl_alt_del echo flux guest hex idle kat kit modem moose neon nico orbit phreak radio skye soda static tux vinyl".split(separator:" ") {
            let p = u.prefix { "@+".contains($0) }
            main.put(String(u.dropFirst(p.count)),prefix:String(p))
        }
        select(main)
        let chat: [(Int,String)] = [
            (3,"*** Now talking in #afterhours"),
            (3,"*** Topic is '\(main.topic)'"),
            (3,"*** Set by pixel on Sat Jul 15 20:42:10 2000"),
            (1,"<pixel> evening all :)"),
            (1,"<byte> hey pixel!"),
            (1,"<nova> anyone got a good winamp skin?"),
            (1,"<zero> classic. always classic."),
            (6,"* cassette turns up the volume"),
            (1,"<cassette> now playing: \u{3}12Orbital - Halcyon + On + On\u{f}  [192kbps]"),
            (1,"<wisp> oh wow i haven't heard that in ages"),
            (3,"*** modem (~56k@dialup.net) has joined #afterhours"),
            (1,"<modem> finally connected. nobody call my house"),
            (1,"<echo> lol"),
            (1,"<pixel> welcome back modem"),
            (1,"<modem> did i miss anything?"),
            (1,"<zero> only the entire internet"),
            (6,"* nova hands modem a spare phone line"),
            (1,"<byte> just finished my homepage btw"),
            (1,"<byte> got the visitor counter working and everything"),
            (1,"<skye> does it have a guestbook?"),
            (1,"<byte> of course :D"),
            (1,"<skye> signing it as we speak"),
            (3,"*** guest (~guest@localhost) has joined #afterhours"),
            (1,"<guest> hey everyone!"),
            (1,"<nova> heya guest"),
            (1,"<pixel> hey guest, welcome to the night shift :)")
        ]
        for (i,line) in chat.enumerated() {
            var (color,text) = line
            let own = text.hasPrefix("<guest>")
            if text.first == "<", let end = text.firstIndex(of:">") {
                let sender = String(text[..<end].dropFirst())
                let body = String(text[end...].dropFirst(2))
                text = main.message(sender,body)
                if !own && mentioned(in:body) { color = 4 }
            }
            log(text,color,time:"21:" + String(format:"%02d:%02d",4+i/3,i%3*19),ownMessage:own)
        }
        for r in rooms { r.unread = false }
    }
}
