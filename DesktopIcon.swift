import AppKit

enum DesktopIcon {
    static let names = ["Electric Cyan","Sapphire","Hot Pink","Amber","Matrix Green","Orchid","Ice Blue","Indigo","Citrus","Arctic White","Slate","Mint","Tangerine","Magenta","Lime","Bubblegum","Periwinkle","Golden Orange","Turquoise","Violet"]
    static let whiteIndex = 9
    static var selected:Int {
        let index = preferences.integer(forKey:"desktopIconNumber")-1
        return names.indices.contains(index) ? index : whiteIndex
    }
    static func image(_ index:Int) -> NSImage? {
        guard let url = Bundle.main.url(forResource:String(format:"%02d",index+1),withExtension:"png",subdirectory:"Icons") else { return nil }
        return NSImage(contentsOf:url)
    }
    static let logo = image(whiteIndex)
    static func drawLogo(in rect:NSRect) {
        logo?.draw(in:rect,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:[.interpolation:NSImageInterpolation.high])
    }
    static func install(_ index:Int, in folder:URL) throws {
        let fm = FileManager.default
        let target = Bundle.main.bundleURL
        let shortcut = folder.appendingPathComponent("Prothid.fileloc")
        let legacy = folder.appendingPathComponent("Prothid.app")
        guard let icon = image(index) else { throw CocoaError(.fileReadNoSuchFile) }
        let data = try PropertyListSerialization.data(fromPropertyList:["URL":target.absoluteString],format:.xml,options:0)
        if fm.fileExists(atPath:shortcut.path) || (try? fm.destinationOfSymbolicLink(atPath:shortcut.path)) != nil {
            let attributes = try fm.attributesOfItem(atPath:shortcut.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                  try Data(contentsOf:shortcut) == data else { throw CocoaError(.fileWriteFileExists) }
        } else {
            try data.write(to:shortcut,options:.withoutOverwriting)
        }
        guard NSWorkspace.shared.setIcon(icon,forFile:shortcut.path,options:[]) else { throw CocoaError(.fileWriteUnknown) }
        try fm.setAttributes([.extensionHidden:true],ofItemAtPath:shortcut.path)
        if (try? fm.destinationOfSymbolicLink(atPath:legacy.path)) == target.path {
            try fm.removeItem(at:legacy)
        }
        NSWorkspace.shared.noteFileSystemChanged(shortcut.path)
        preferences.set(index+1,forKey:"desktopIconNumber")
        NSApp.applicationIconImage = icon
    }
}

private final class IconTile:NSButton {
    override func draw(_ rect:NSRect) {
        if state == .on || isHighlighted {
            let outline = NSBezierPath(roundedRect:bounds.insetBy(dx:1,dy:1),xRadius:10,yRadius:10)
            divider.setFill()
            outline.fill()
            if state == .on {
                accent.setStroke()
                outline.lineWidth = 1.5
                outline.stroke()
            }
        }
        image?.draw(in:bounds.insetBy(dx:10,dy:10),from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:[.interpolation:NSImageInterpolation.high])
    }
}

final class IconPanel:SquarePanel {
    private var index = DesktopIcon.selected
    private var tiles = [IconTile]()
    private let caption = NSTextField(labelWithString:"")
    private let feedback = NSTextField(labelWithString:"")
    init() {
        super.init("Desktop icon",width:432,height:458)
        let view = contentView!
        for i in DesktopIcon.names.indices {
            let tile = IconTile(frame:NSRect(x:20+80*(i%5),y:332-80*(i/5),width:72,height:72))
            tile.isBordered = false
            tile.tag = i
            tile.image = DesktopIcon.image(i)
            tile.toolTip = DesktopIcon.names[i]
            tile.setAccessibilityLabel(DesktopIcon.names[i])
            tile.target = self
            tile.action = #selector(choose(_:))
            view.addSubview(tile)
            tiles.append(tile)
        }
        caption.frame = NSRect(x:18,y:24,width:185,height:20)
        caption.font = uiFont(13,true)
        caption.textColor = primary
        view.addSubview(caption)
        feedback.frame = NSRect(x:18,y:59,width:396,height:21)
        feedback.font = .systemFont(ofSize:12)
        view.addSubview(feedback)
        for title in ["Apply","Cancel"] {
            let button = SquareButton(title:title,target:self,action:title=="Apply" ? #selector(applyIcon) : #selector(cancelOperation(_:)))
            button.primary = title=="Apply"
            button.keyEquivalent = button.primary ? "\r" : "\u{1b}"
            button.fit(atRight:button.primary ? 412 : 336)
            view.addSubview(button)
        }
        choose(tiles[index])
    }
    @objc private func choose(_ tile:IconTile) {
        index = tile.tag
        for t in tiles { t.state = t === tile ? .on : .off }
        caption.stringValue = DesktopIcon.names[index]
        feedback.textColor = secondary
        feedback.stringValue = "Applies to the Desktop shortcut and Dock on this Mac."
    }
    @objc private func applyIcon() {
        do {
            let folder = try FileManager.default.url(for:.desktopDirectory,in:.userDomainMask,appropriateFor:nil,create:false)
            try DesktopIcon.install(index,in:folder)
            NSApp.stopModal(withCode:.OK)
        } catch {
            feedback.textColor = danger
            feedback.stringValue = (error as NSError).code == NSFileWriteFileExistsError
                ? "A different Prothid shortcut already exists on the Desktop."
                : "Couldn’t update the shortcut. Check Desktop access."
        }
    }
    override func cancelOperation(_ sender:Any?) { NSApp.stopModal(withCode:.cancel) }
    func run(over parent:NSWindow?) {
        place(over:parent)
        defer { orderOut(nil) }
        NSApp.runModal(for:self)
    }
}
