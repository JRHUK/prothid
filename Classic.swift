import AppKit

func rgb(_ value: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(value >> 16 & 255)/255, green: CGFloat(value >> 8 & 255)/255, blue: CGFloat(value & 255)/255, alpha: 1)
}

let inks = [0xffffff,0x000000,0x000080,0x009300,0xff0000,0x7f0000,0x9c009c,0xfc7f00,0xffff00,0x00fc00,0x009393,0x00ffff,0x0000fc,0xff00ff,0x7f7f7f,0xd2d2d2].map(rgb)
let inkNames = ["White","Black","Navy","Green","Red","Maroon","Purple","Orange","Yellow","Lime","Teal","Cyan","Blue","Pink","Grey","Silver"]
func colourChip(_ i:Int) -> NSImage {
    NSImage(size:NSSize(width:16,height:16),flipped:false) { rect in
        fill(rect,shade)
        fill(rect.insetBy(dx:1,dy:1),inks[i])
        return true
    }
}
let face = rgb(0xefefef), white = NSColor.white, black = NSColor.black
let shade = rgb(0x808080), dark = rgb(0x404040)
let themes = ["Classic","Midnight","Terminal","Ocean","Paper","Amethyst","Amber CRT","Ice Blue","Cherry Blossom","Graphite","Lagoon","Synthwave","Sage","DOS Blue","Monokai Night"]
private let faces = [
    ("Fixedsys Excelsior","Fixedsys"), ("Menlo","Menlo"), ("Monaco","Monaco"),
    ("Courier","Courier"), ("Prothid Fixed","ProthidFixed"), ("Andale Mono","AndaleMono"),
    ("Courier New","CourierNewPSMT"), ("PT Mono","PTMono-Regular"), ("Menlo Bold","Menlo-Bold"),
    ("Courier Bold","Courier-Bold"), ("PT Mono Bold","PTMono-Bold"), ("Lucida Grande","LucidaGrande"),
    ("Tahoma","Tahoma"), ("Verdana","Verdana"), ("System Mono","System Mono")
]
let typefaces = faces.map { $0.0 }
let textSizes = [12,14,16,18,20,21,22,24,26,28,32,48]
private let presets = [
    [0xffffff,0x000000,0x009300,0x9c009c,0x000000,0x7f7f7f,0x000000],
    [0x101633,0xe0e6ff,0x4ae698,0xff8eff,0x71bdff,0x91a0b3,0xc8daff],
    [0x001409,0x65ff85,0xc3ff75,0xffcb66,0x73ffda,0x5aa374,0x65ff85],
    [0x052735,0xd9f5ff,0x57e7cd,0xffbe92,0x7acaff,0x8bb6c6,0xa4eaff],
    [0xfff6e2,0x382712,0x356013,0xa03231,0x00559d,0x796952,0x543722],
    [0x241930,0xf1dfff,0xb1efa9,0xff99d6,0x8fdcff,0xb3a3bd,0xe3b2ff],
    [0x1c1004,0xffbf57,0xffdf91,0xff9360,0xfff2bd,0xc89660,0xffce72],
    [0xf0f7ff,0x112d47,0x006154,0x842b79,0x124dac,0x53677a,0x163d6b],
    [0xfff5f8,0x412132,0x306443,0x96234f,0x642da2,0x765866,0x70204b],
    [0x1f2024,0xf3f3f3,0x93d7af,0xeab2ff,0x96c9ff,0xa5abb4,0xdae0ea],
    [0x032726,0xd5fff5,0x68eaca,0xffb390,0xffe175,0x8bb9b5,0x85efef],
    [0x170d29,0xffeeff,0x4aebff,0xff77bf,0xffde68,0xb09ad1,0xdac3ff],
    [0xf2f6eb,0x1f3025,0x266138,0x80325c,0x235583,0x566853,0x294c35],
    [0x000084,0xffffff,0x55ffff,0xff99ff,0xffff55,0xaaaaff,0x55ffff],
    [0x212022,0xfcfcfa,0x939293,0xb3db82,0xa99dec,0x939293,0xfcfcfa]
]
let preferences = UserDefaults.standard
let night = themes.count-1
private let savedTheme = preferences.object(forKey:"workspaceTheme") as? Int ?? night
var theme = themes.indices.contains(savedTheme) ? savedTheme : night
var family = 0
var defaultChatSize:Int { theme == night ? 14 : 18 }
var pointSize = 14
var smoothText = false
var lineGap = 2
func loadTypography() {
    let key = "typography.\(theme)"
    let values = preferences.dictionary(forKey:key) as? [String:Int] ?? [:]
    let legacy = theme != night && theme != 0 && preferences.integer(forKey:"theme") == theme
    let oldFont = preferences.integer(forKey:"typeface")
    let font = values["font"] ?? (legacy ? (oldFont == 0 ? 4 : oldFont) : theme == night ? faces.count-1 : 0)
    let size = values["size"] ?? (legacy ? preferences.integer(forKey:"pointSize") : defaultChatSize)
    family = typefaces.indices.contains(font) ? font : 0
    pointSize = textSizes.contains(size) ? size : defaultChatSize
    lineGap = min(6,max(0,values["gap"] ?? (legacy ? preferences.integer(forKey:"lineGap") : 2)))
    smoothText = (values["smooth"] ?? (legacy ? preferences.integer(forKey:"smoothText") : theme == night ? 1 : 0)) == 1
    updateFont()
}
func palette(_ index:Int) -> [Int] {
    let saved = preferences.array(forKey:"colours.\(index)") as? [Int]
    guard let saved, saved.count == presets[index].count else { return presets[index] }
    return saved
}
var colours = palette(theme).map(rgb)
var paper:NSColor { colours[0] }
var ink:NSColor { colours[1] }
private func bundledFont(_ name:String) -> CGFont? {
    guard let url = Bundle.main.url(forResource:name,withExtension:"ttf"),
          let provider = CGDataProvider(url:url as CFURL) else { return nil }
    return CGFont(provider)
}
private let fixedsys = bundledFont("Fixedsys")
private let heavy = bundledFont("ProthidFixed")
private func createFont() -> NSFont {
    let size = CGFloat(pointSize)
    if family == faces.count-1 { return .monospacedSystemFont(ofSize:size,weight:.medium) }
    if family == 4, let heavy { return CTFontCreateWithGraphicsFont(heavy,size,nil,nil) }
    if family == 0, let fixedsys { return CTFontCreateWithGraphicsFont(fixedsys,size,nil,nil) }
    return NSFont(name:faces[family].1,size:size) ?? .monospacedSystemFont(ofSize:size,weight:.regular)
}
private var currentFont = createFont()
var chatHeight:CGFloat {
    let natural = ceil(currentFont.ascender-currentFont.descender+currentFont.leading)
    return (family == faces.count-1 ? max(natural,ceil(currentFont.pointSize*1.5)-2) : natural) + CGFloat(lineGap)
}
func updateFont() {
    currentFont = createFont()
    chatStyle = makeParagraph()
}
private var darkPaper:Bool {
    paper.redComponent*0.213 + paper.greenComponent*0.715 + paper.blueComponent*0.072 < 0.45
}
func tint(_ n:Int) -> NSColor {
    switch n {
    case 1: return ink
    case 3: return colours[2]
    case 6: return colours[3]
    case 12 where theme != 0: return colours[4]
    case 5 where darkPaper: return rgb(0xffb799)
    case 14: return colours[5]
    case 2 where darkPaper: return colours[4]
    case 4 where darkPaper: return rgb(0xff8080)
    default: return inks[n % 16]
    }
}
func uiFont(_ s: CGFloat = 13, _ bold: Bool = false) -> NSFont {
    .monospacedSystemFont(ofSize:s,weight:bold ? .semibold : .regular)
}
func mono() -> NSFont { currentFont }

func pixelText(_ draw: () -> Void) {
    guard !smoothText, let context = NSGraphicsContext.current?.cgContext else { draw(); return }
    context.saveGState()
    context.setShouldAntialias(false)
    context.setShouldSmoothFonts(false)
    context.setShouldSubpixelPositionFonts(false)
    draw()
    context.restoreGState()
}

private let badgeColor = NSAttributedString.Key("ProthidTopicBackground")

final class ChatText: NSTextView {
    var padding:CGFloat = 0
    override var textContainerOrigin:NSPoint {
        var p = super.textContainerOrigin
        p.y += padding
        return p
    }
    func anchor() {
        guard let manager = layoutManager, let container = textContainer else { return }
        manager.ensureLayout(for:container)
        let offset = max(0,floor(bounds.height - manager.usedRect(for:container).height - 2 * textContainerInset.height))
        if padding != offset {
            padding = offset
            invalidateTextContainerOrigin()
            needsDisplay = true
        }
    }
    override func draw(_ rect:NSRect) {
        if !drawsBackground, let manager = layoutManager, let container = textContainer, let storage = textStorage {
            let origin = textContainerOrigin
            let visible = manager.glyphRange(forBoundingRect:rect.offsetBy(dx:-origin.x,dy:-origin.y),in:container)
            let range = manager.characterRange(forGlyphRange:visible,actualGlyphRange:nil)
            storage.enumerateAttribute(badgeColor,in:range) { value,span,_ in
                guard let color = value as? NSColor else { return }
                let glyphs = manager.glyphRange(forCharacterRange:span,actualCharacterRange:nil)
                manager.enumerateLineFragments(forGlyphRange:glyphs) { fragment,_,_,row,_ in
                    let part = NSIntersectionRange(glyphs,row)
                    guard part.length > 0 else { return }
                    let chars = manager.characterRange(forGlyphRange:part,actualGlyphRange:nil)
                    let line = CTLineCreateWithAttributedString(storage.attributedSubstring(from:chars))
                    let ink = CTLineGetImageBounds(line,nil)
                    guard !ink.isEmpty else { return }
                    let baseline = manager.location(forGlyphAt:part.location)
                    let box = NSRect(x:origin.x+fragment.minX+baseline.x+ink.minX,
                                     y:origin.y+fragment.minY+baseline.y-ink.maxY,width:ink.width,height:ink.height)
                    let pad = max(0,min(5,floor((fragment.height-ink.height)/2)))
                    fill(box.insetBy(dx:-pad,dy:-pad),color)
                }
            }
        }
        pixelText { super.draw(rect) }
    }
}

final class ChatField: NSTextField {
    var isTopic = false
    override func draw(_ rect:NSRect) {
        pixelText {
            if isTopic { drawTopicLine(attributedStringValue,in:bounds.insetBy(dx:2,dy:0),font:mono(),truncate:false) }
            else { super.draw(rect) }
        }
    }
}

private var chatStyle = makeParagraph()
private func makeParagraph() -> NSParagraphStyle {
    let style = NSMutableParagraphStyle()
    style.minimumLineHeight = chatHeight
    style.maximumLineHeight = chatHeight
    return style
}

func format(_ line: Line, stamps: Bool, header:Bool = false) -> NSAttributedString {
    let out = NSMutableAttributedString()
    var fg:Int?, bg: Int?, bold = false, underline = false, italic = false, reverse = false
    var chunk = ""
    func flush() {
        guard !chunk.isEmpty else { return }
        let a = fg.map { !header && bg == nil && darkPaper ? tint($0) : inks[$0 % 16] } ?? (header ? black : tint(line.color))
        let b = bg.map { inks[$0 % 16] } ?? (header ? white : paper)
        var attr: [NSAttributedString.Key:Any] = [.font:mono(),.ligature:0,.paragraphStyle:chatStyle,.foregroundColor:reverse ? b : a]
        if bold { attr[.strokeWidth] = -4.0 }
        if bg != nil || reverse {
            let padded = chunk.hasPrefix(" ") && chunk.hasSuffix(" ") && !chunk.allSatisfy(\.isWhitespace)
            attr[padded ? badgeColor : .backgroundColor] = reverse ? a : b
        }
        if underline { attr[.underlineStyle] = 1 }
        if italic { attr[.obliqueness] = 0.2 }
        out.append(NSAttributedString(string: chunk, attributes:attr))
        chunk = ""
    }
    if stamps {
        out.append(NSAttributedString(string:"[\(line.time)] ",attributes:[.font:mono(),.foregroundColor:tint(14),.paragraphStyle:chatStyle,.ligature:0]))
    }
    var s = line.body[...]
    if line.ownMessage, let end = s.firstIndex(of:">") {
        out.append(NSAttributedString(string:String(s[...end]),attributes:[.font:mono(),.paragraphStyle:chatStyle,.foregroundColor:colours[4],.ligature:0]))
        s = s[s.index(after:end)...]
    }
    func number() -> Int? {
        let n = s.prefix(2).prefix { $0.isASCII && $0.isNumber }
        s = s.dropFirst(n.count)
        return Int(n)
    }
    while let c = s.popFirst() {
        if c >= " " { chunk.append(c); continue }
        flush()
        switch c {
        case "\u{2}": bold.toggle()
        case "\u{1f}": underline.toggle()
        case "\u{1d}": italic.toggle()
        case "\u{16}": reverse.toggle()
        case "\u{f}": bold = false; underline = false; italic = false; reverse = false; fg = nil; bg = nil
        case "\u{3}":
            if let n = number() {
                fg = n
                if s.first == ",", let next = s.dropFirst().first, next.isASCII && next.isNumber { s.removeFirst(); bg = number() }
            } else { fg = nil; bg = nil }
        default: break
        }
    }
    flush()
    return out
}

func fill(_ rect: NSRect, _ color: NSColor) { color.setFill(); rect.fill() }
func label(_ s: String, _ rect: NSRect, _ color: NSColor = primary, _ f: NSFont = uiFont(), center: Bool = false) {
    let style = NSMutableParagraphStyle()
    style.lineBreakMode = .byTruncatingTail
    if center { style.alignment = .center }
    let h = ceil(f.ascender - f.descender)
    (s as NSString).draw(in:NSRect(x:rect.minX,y:floor(rect.midY-h/2),width:rect.width,height:h+2),withAttributes:[.foregroundColor:color,.font:f,.paragraphStyle:style,.kern:0])
}

func drawTopic(_ topic:String,in rect:NSRect) {
    drawTopicLine(format(Line(time:"",body:topic,color:14),stamps:false),in:rect,font:interfaceFont,truncate:true)
}

private func drawTopicLine(_ value:NSAttributedString,in rect:NSRect,font:NSFont,truncate:Bool) {
    guard rect.width > 0, let context = NSGraphicsContext.current?.cgContext else { return }
    let text = NSMutableAttributedString(attributedString:value)
    let range = NSRange(location:0,length:text.length)
    text.removeAttribute(.paragraphStyle,range:range)
    text.addAttribute(.font,value:font,range:range)
    var line = CTLineCreateWithAttributedString(text)
    if truncate && CTLineGetTypographicBounds(line,nil,nil,nil) > rect.width {
        let ellipsis = CTLineCreateWithAttributedString(NSAttributedString(string:"…",attributes:[.font:font,.foregroundColor:secondary]))
        guard let clipped = CTLineCreateTruncatedLine(line,rect.width,.end,ellipsis) else { return }
        line = clipped
    }
    context.saveGState()
    defer { context.restoreGState() }
    context.clip(to:rect)
    context.translateBy(x:rect.minX,y:rect.midY+font.capHeight/2)
    context.scaleBy(x:1,y:-1)
    context.textMatrix = .identity
    context.textPosition = .zero
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        let attributes = CTRunGetAttributes(run) as NSDictionary
        guard let background = attributes[badgeColor] as? NSColor else { continue }
        let bounds = CTRunGetImageBounds(run,nil,CFRange(location:0,length:0))
        guard !bounds.isEmpty else { continue }
        context.setFillColor(background.cgColor)
        let pad = max(0,min(5,floor((rect.height-bounds.height)/2)))
        context.fill(bounds.insetBy(dx:-pad,dy:-pad))
    }
    CTLineDraw(line,context)
}

func windowMark(_ symbol:String,_ rect:NSRect,_ color:NSColor) {
    let x = rect.midX, y = rect.midY
    let path = NSBezierPath()
    path.lineWidth = 1.5
    switch symbol {
    case "−":
        path.move(to:NSPoint(x:x-5,y:y))
        path.line(to:NSPoint(x:x+5,y:y))
    case "□":
        path.appendRect(NSRect(x:x-4.5,y:y-4.5,width:9,height:9))
    case "❐":
        path.appendRect(NSRect(x:x-5,y:y-2,width:7,height:7))
        path.move(to:NSPoint(x:x-2,y:y-3))
        path.line(to:NSPoint(x:x-2,y:y-5))
        path.line(to:NSPoint(x:x+5,y:y-5))
        path.line(to:NSPoint(x:x+5,y:y+2))
        path.line(to:NSPoint(x:x+3,y:y+2))
    default:
        for d:CGFloat in [-4.5,4.5] {
            path.move(to:NSPoint(x:x-4.5,y:y+d))
            path.line(to:NSPoint(x:x+4.5,y:y-d))
        }
    }
    color.setStroke()
    path.stroke()
}

let canvas = rgb(0x212022), selectionFill = rgb(0x2c2a2e), divider = rgb(0x38353b)
let primary = rgb(0xfcfcfa), secondary = rgb(0x939293), accent = rgb(0xa99dec)
let positive = rgb(0xb3db82), warning = rgb(0xf9d978), danger = rgb(0xed6c89)
let interfaceFont = NSFont.monospacedSystemFont(ofSize:14,weight:.medium)
private let nickPalette = [0xff6188,0xfc9867,0xffd866,0xa9dc76,0x78dce8,0xab9df2,0xed6c89,0xd4996e,0xf9d978,0xb3db82,0x91dae6,0xa99dec,0xff7494,0xffaf75,0xc4e29a,0xa0f1ff,0xb6aaff,0x7ba4ff,0x6799f3].map(rgb)
func nickInk(_ name:String) -> NSColor {
    if paper.brightnessComponent > 0.65 { return colours[6] }
    var started = false
    let base = name.prefix { c in
        if c == "_" || c == "|" { return !started }
        started = true
        return true
    }
    let code = base.lowercased().unicodeScalars.reduce(UInt32(5381)) { value,c in
        value ^ ((value << 5) &+ (value >> 2) &+ c.value)
    }
    return nickPalette[Int(code)%nickPalette.count]
}
private let urls = try! NSRegularExpression(pattern:#"https?://[^\s<>"]+"#,options:.caseInsensitive)
func messageRow(_ line:Line, stamps:Bool) -> NSAttributedString {
    var display = line
    if display.body.hasPrefix("*** ") { display.body.removeFirst(2) }
    let result = NSMutableAttributedString(attributedString:format(display,stamps:stamps))
    let text = result.string as NSString
    let range = NSRange(location:0,length:result.length)
    if display.body.first == "<", let end = display.body.firstIndex(of:">"), !line.ownMessage {
        let prefix = String(display.body[...end])
        let nick = String(prefix.dropFirst().dropLast())
        let span = text.range(of:prefix)
        if span.location != NSNotFound { result.addAttribute(.foregroundColor,value:nickInk(nick),range:span) }
    }
    for match in urls.matches(in:result.string,range:range) {
        if let url = URL(string:text.substring(with:match.range)) {
            result.addAttributes([.link:url,.underlineStyle:1,.foregroundColor:ink],range:match.range)
        }
    }
    return result
}

func lightning(_ x:CGFloat,_ y:CGFloat) {
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.saveGState()
    defer { ctx.restoreGState() }
    ctx.translateBy(x:x,y:y)
    ctx.setShouldAntialias(false)
    func box(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ c:Int) {
        fill(NSRect(x:x,y:y,width:w,height:h),rgb(c))
    }
    let k = 0x121222, blue = 0x174de5, cyan = 0x00efef, gold = 0xffbf00
    box(0,1,16,11,k);box(1,0,14,13,k);box(1,1,14,11,blue);box(1,1,14,1,cyan);box(2,12,5,2,k);box(2,14,3,1,k);box(2,15,1,1,k);box(3,12,2,1,blue)
    for i in 0..<8 {
        let a = 8-i*3/4
        box(a-1,i,7,2,k);box(a,i,5,1,gold);box(a,i,1,1,0xffff00)
    }
    for i in 0..<9 {
        let a = 8-i/2
        box(a-1,i+6,7-i/2,2,k);box(a,i+6,5-i/2,1,0xffff00)
    }
}
