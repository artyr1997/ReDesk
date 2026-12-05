import AppKit

/// where one can give something for re: space (the guide's last slide, Settings › DONATE)
let donateURL = URL(string: "https://ko-fi.com/artursavytskyi")!

/// The guide, as the sheet that comes in a box with something to put together: a page a thing, a drawing in thin
/// lines that shows it being done, over and over (the desk, its words and windows, the keys pressed), its parts
/// lettered in black boxes with dotted lines to them, and a few words and the keys beside it. ← → or BACK /
/// NEXT step through the pages. It opens by itself each time ReDesk starts (Settings › Guide at start), and
/// with ⌘G (DeskKey.guide) whenever one likes. Every drawing is made here, in code (GuideScenes).
final class GuidePopup: Popup {
    static let shared = GuidePopup(width: 1600)

    /// one page: its title, its words, its parts (a letter, what it is), its keys (the keys, what they do),
    /// what it shows (drawn, looping every `period` seconds)
    struct Slide {
        let title: String
        let words: String
        var parts: [(String, String)] = []
        let keys: () -> [(String, String)]
        let period: Double
        let scene: (Pen) -> Void
        /// buttons opening a pane of System Settings (or a page): its name, its address
        var open: [(String, String)] = []
    }

    static func key(_ k: DeskKey) -> String { k.shortcut.text }

    static let slides: [Slide] = [
        Slide(title: "The desk",
              words: "Your Re apps live here: their words in the corners, their windows tiled in the middle, the wallpaper behind.",
              parts: [("A", "the apps, a word each"), ("B", "your windows"), ("C", "wallpapers"), ("D", "desktops")],
              keys: { [("→", "the next page")] }, period: 6, scene: GuideScenes.welcome),
        Slide(title: "Before you begin",
              words: "For a quiet desk, put away what the Mac puts on it.",
              parts: [("1", "clear the desktop"), ("2", "hide the menu bar"), ("3", "hide the Dock"), ("4", "keep only the Re apps")],
              keys: { [("⌥⌘D", "hide the Dock")] }, period: 5, scene: GuideScenes.calm,
              open: [("Menu Bar", "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension"),
                     ("Desktop & Dock", "x-apple.systempreferences:com.apple.Desktop-Settings.extension")]),
        Slide(title: "Open an app",
              words: "Click a corner's word. With only the desk in front, its letter does it too.",
              parts: [("A", "FILE · SURF · TERM · NOTE")],
              keys: { [([DeskKey.openFile, .openSurf, .openTerm, .openNote].map(key).joined(separator: " "), "the four apps")] },
              period: 5, scene: GuideScenes.open),
        Slide(title: "Tiled",
              words: "The windows share the middle by themselves. Off, they float; on, each glides back to its place.",
              keys: { [(key(.tiling), "tiling on / off")] }, period: 6, scene: GuideScenes.tiling),
        Slide(title: "Layouts",
              words: "How the windows stand. Step through them, or make the one in front the main one.",
              keys: { [("\(key(.arrange1)) … \(key(.arrange9))", "a layout, by its number"), (key(.nextArrangement), "the next one"),
                       (key(.promote), "the main one")] },
              period: 8, scene: GuideScenes.layouts),
        Slide(title: "Your own layouts",
              words: "Cut a place in two, take one out, pull the lines. Nine at most, each on ⌘ and its number.",
              parts: [("A", "a place: double click, V, H"), ("B", "a line: drag it"), ("C", "the layouts")],
              keys: { [(key(.layouts), "the layouts"), ("V  H", "cut it"), ("⌫", "take it out"), ("N  R", "new · rename"), ("↩", "use it")] },
              period: 8, scene: GuideScenes.constructor),
        Slide(title: "Move and resize",
              words: "The focus to the nearest window, trade places with it, or pull the edge between.",
              keys: { [("\(key(.focusLeft)) \(key(.focusRight)) \(key(.focusUp)) \(key(.focusDown))", "focus"),
                       ("\(key(.tradeLeft)) \(key(.tradeRight))", "trade places"),
                       ("\(key(.resizeLeft)) \(key(.resizeRight))", "resize")] },
              period: 9, scene: GuideScenes.move),
        Slide(title: "A window, or the desk",
              words: "The window with the focus has a diamond. Give the focus to the desk, and back.",
              parts: [("A", "the focus")],
              keys: { [(key(.focusDesk), "the window / the desk")] }, period: 5, scene: GuideScenes.focus),
        Slide(title: "Flush, almost full",
              words: "Flush joins the windows into one glass. Almost full lets them take the whole screen.",
              keys: { [(key(.flush), "flush"), (key(.almostFull), "almost full")] }, period: 8, scene: GuideScenes.flush),
        Slide(title: "Wallpapers, desktops",
              words: "Step through your wallpapers. Each desktop keeps its own windows; take one along.",
              parts: [("A", "wallpapers"), ("B", "desktops")],
              keys: { [("\(key(.wallpaperBack)) \(key(.wallpaperNext))", "wallpaper"), ("\(key(.desktopUp)) \(key(.desktopDown))", "desktop"),
                       ("\(key(.carryUp)) \(key(.carryDown))", "take the window there")] },
              period: 8, scene: GuideScenes.wallpapers),
        Slide(title: "Where things stand",
              words: "Take a corner's word by its number and move it, corner to corner, while ⌃ is held. The pieces on the sides, and the wave, trade places too.",
              parts: [("1 2 3 4", "the corners")],
              keys: { [("⌃ 1…4  ←→↑↓", "that corner's word"), ("⌃⌥ ← →", "the sides' pieces"), ("⌃⌥ ↑ ↓", "the wave")] },
              period: 9, scene: GuideScenes.corners),
        Slide(title: "Inside the apps",
              words: "The same with the app in front: its side buttons, its pieces on the sides, its title and its foot.",
              parts: [("1 2 3 4", "its corners"), ("A", "the title"), ("C", "the sides' pieces")],
              keys: { [("⌃ 1…4  ←→↑↓", "that corner's button"), ("⌃⌥ ← →", "the sides' pieces"), ("⌃⌥ ↑ ↓", "the title, top or foot")] },
              period: 9, scene: GuideScenes.inside),
        Slide(title: "Your words",
              words: "Any button's word, in any language: four characters, written in capitals.",
              parts: [("A", "a right click")],
              keys: { [("⌃⌥ 1…4", "the word in that corner"), ("Esc", "as it was"), ("↩", "with nothing: its own again")] },
              period: 7, scene: GuideScenes.words),
        Slide(title: "Letter sizes",
              words: "As in a browser: the words in the windows, and the side buttons, bigger or smaller.",
              parts: [("A", "the words"), ("B", "the side buttons")],
              keys: { [("⌘=  ⌘-", "the words"), ("⌘⇧=  ⌘⇧-", "the side buttons")] }, period: 8, scene: GuideScenes.sizes),
        Slide(title: "Your spacing",
              words: "The edges nearer or further: the desk's, or the app's in front. Hold A for every app at once.",
              keys: { [("\(key(.sidesIn)) \(key(.sidesOut))", "across"), ("\(key(.wordsIn)) \(key(.wordsOut))", "down"), ("fn A", "every app")] },
              period: 7, scene: GuideScenes.spacing),
        Slide(title: "The dashboard",
              words: "Your Mac, now: processors, memory, disk, battery, Wi-Fi.",
              keys: { [(key(.dashboard), "the dashboard")] }, period: 6, scene: GuideScenes.dashboard),
        Slide(title: "Settings, keys",
              words: "Everything can be switched in Settings. Every key of every app can be your own.",
              parts: [("A", "a click, then new keys")],
              keys: { [(key(.settings), "settings · a right click"), (key(.keys), "the keys")] }, period: 6, scene: GuideScenes.settings),
        Slide(title: "The lock screen",
              words: "Behind your wallpaper. UNLOCK, then your Mac's own password.",
              keys: { [(key(.lock), "lock")] }, period: 6, scene: GuideScenes.lock),
        Slide(title: "Come back any time",
              words: "This guide opens again whenever you like, from the desk or any Re app.",
              keys: { [(key(.guide), "this guide")] }, period: 4, scene: GuideScenes.again),
        Slide(title: "Support re: space",
              words: "Made by one person, slowly and with care. A coffee keeps the apps growing.",
              keys: { [("ko-fi.com/artursavytskyi", "")] }, period: 4, scene: GuideScenes.coffee,
              open: [("Donate on Ko-fi", donateURL.absoluteString)]),
    ]

    private(set) var index = 0
    private weak var page: GuideSheet?

    override var closesWhenLeft: Bool { false }

    override func width(on screen: NSRect) -> CGFloat { screen.width - 120 }

    override func build() -> NSView {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let page = GuideSheet(popup: self, index: index, height: screen.height - 160)
        self.page = page
        return page
    }

    /// from the first page each time
    override func show() {
        index = 0
        super.show()
        page?.start()
    }

    override func close() {
        page?.stop()
        super.close()
    }

    func step(_ by: Int) {
        let next = index + by
        if next >= Self.slides.count { return close() }
        guard next >= 0, next != index else { return }
        index = next
        page?.stop()
        refresh()
        page?.start()
        page?.alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            page?.animator().alphaValue = 1
        }
    }

    override func keyDown(with event: NSEvent) {
        switch Int(event.keyCode) {
        case 123: step(-1)  // ←
        case 124, 49, 36: step(1)  // →, Space, ↩
        default: super.keyDown(with: event)
        }
    }

    /// each time ReDesk starts (unless turned off in Settings): the guide, once the desk has come up
    static var atStart: Bool {
        get { UserDefaults.standard.object(forKey: "guideAtStart") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "guideAtStart") }
    }

    static func whenStarting() {
        guard atStart else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { shared.show() }
    }

    /// --render-popups: each page as a picture
    func render(_ each: (Int) -> Void) {
        for i in Self.slides.indices {
            index = i
            each(i)
        }
        index = 0
    }
}

// ── the page ──

/// One page, drawn whole: at the top RE:DESK in a black box and the page's title over a heavy rule; on the left
/// its number, title, words, its parts and its keys; on the right the drawing, looping; at the foot the page's
/// number between thin lines, the keys to go on, BACK and NEXT.
final class GuideSheet: NSView {
    private weak var popup: GuidePopup?
    private let index: Int
    private var slide: GuidePopup.Slide { GuidePopup.slides[index] }
    private var timer: Timer?
    private var began = CACurrentMediaTime()
    /// --render-popups: the drawings as they are this many seconds in
    static var still: Double?
    /// where to click, found as they were drawn
    private var hits: [(NSRect, () -> Void)] = []

    init(popup: GuidePopup, index: Int, height: CGFloat) {
        self.popup = popup
        self.index = index
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: height).isActive = true
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func start() {
        stop()
        began = CACurrentMediaTime()
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.needsDisplay = true }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // ── drawn ──

    private func ink(_ a: CGFloat) -> NSColor { NSColor(white: 1, alpha: a) }
    private static let dark = NSColor(white: 0.08, alpha: 0.92)

    @discardableResult
    private func write(_ s: String, _ font: NSFont, _ alpha: CGFloat, kern: CGFloat = 0, at p: NSPoint, right: Bool = false) -> NSSize {
        let a = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: ink(alpha), .kern: kern])
        let size = a.size()
        a.draw(at: NSPoint(x: right ? p.x - size.width : p.x, y: p.y))
        return size
    }

    private func wrap(_ s: String, _ font: NSFont, _ alpha: CGFloat, x: CGFloat, width: CGFloat, top: CGFloat, spacing: CGFloat = 6, kern: CGFloat = 0) -> CGFloat {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = spacing
        let a = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: ink(alpha), .paragraphStyle: p, .kern: kern])
        let h = ceil(a.boundingRect(with: NSSize(width: max(width, 10), height: 2000), options: [.usesLineFragmentOrigin]).height)
        a.draw(with: NSRect(x: x, y: top - h, width: max(width, 10), height: h), options: [.usesLineFragmentOrigin])
        return h
    }

    /// a black box with its letters in it, as the parts' letters in an instruction sheet
    private func tag(_ s: String, at p: NSPoint, size: CGFloat = 13) -> NSRect {
        let a = NSAttributedString(string: s, attributes: [.font: Popup.noto(size), .foregroundColor: Self.dark, .kern: 1])
        let ts = a.size()
        let r = NSRect(x: p.x, y: p.y, width: max(ts.width + 14, 26), height: 26)
        ink(0.9).setFill()
        r.fill()
        a.draw(at: NSPoint(x: r.midX - ts.width / 2, y: r.midY - ts.height / 2))
        return r
    }

    /// the keys as keycaps: a thin box round them
    private func keycap(_ s: String, at p: NSPoint) -> NSRect {
        let a = NSAttributedString(string: s, attributes: [.font: Popup.noto(14), .foregroundColor: ink(0.9), .kern: 1.2])
        let ts = a.size()
        let r = NSRect(x: p.x, y: p.y, width: ts.width + 22, height: 30)
        ink(0.6).setStroke()
        let path = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        path.lineWidth = 1
        path.stroke()
        a.draw(at: NSPoint(x: r.midX - ts.width / 2, y: r.midY - ts.height / 2))
        return r
    }

    enum Cell { case title, scene, parts, keys }

    /// the pages' ways of laying out their cells (as shares of the room between the top and the foot, from the
    /// bottom left)
    static let layouts: [[(Cell, NSRect)]] = [
        [(.scene, NSRect(x: 0.34, y: 0, width: 0.66, height: 1)), (.title, NSRect(x: 0, y: 0.48, width: 0.34, height: 0.52)),
         (.parts, NSRect(x: 0, y: 0, width: 0.17, height: 0.48)), (.keys, NSRect(x: 0.17, y: 0, width: 0.17, height: 0.48))],
        [(.scene, NSRect(x: 0, y: 0.36, width: 0.62, height: 0.64)), (.title, NSRect(x: 0.62, y: 0.36, width: 0.38, height: 0.64)),
         (.keys, NSRect(x: 0, y: 0, width: 0.62, height: 0.36)), (.parts, NSRect(x: 0.62, y: 0, width: 0.38, height: 0.36))],
        [(.scene, NSRect(x: 0, y: 0, width: 0.64, height: 1)), (.title, NSRect(x: 0.64, y: 0.56, width: 0.36, height: 0.44)),
         (.parts, NSRect(x: 0.64, y: 0.28, width: 0.36, height: 0.28)), (.keys, NSRect(x: 0.64, y: 0, width: 0.36, height: 0.28))],
        [(.title, NSRect(x: 0, y: 0.64, width: 0.42, height: 0.36)), (.keys, NSRect(x: 0.42, y: 0.64, width: 0.33, height: 0.36)),
         (.parts, NSRect(x: 0.75, y: 0.64, width: 0.25, height: 0.36)), (.scene, NSRect(x: 0, y: 0, width: 1, height: 0.64))],
        [(.scene, NSRect(x: 0, y: 0.32, width: 0.6, height: 0.68)), (.parts, NSRect(x: 0, y: 0, width: 0.3, height: 0.32)),
         (.keys, NSRect(x: 0.3, y: 0, width: 0.3, height: 0.32)), (.title, NSRect(x: 0.6, y: 0, width: 0.4, height: 1))],
    ]

    /// a + at each corner of a cell
    private func marks(_ r: NSRect) {
        let arm: CGFloat = 8
        let path = NSBezierPath()
        for c in [NSPoint(x: r.minX, y: r.minY), NSPoint(x: r.maxX, y: r.minY), NSPoint(x: r.minX, y: r.maxY), NSPoint(x: r.maxX, y: r.maxY)] {
            path.move(to: NSPoint(x: c.x - arm, y: c.y)); path.line(to: NSPoint(x: c.x + arm, y: c.y))
            path.move(to: NSPoint(x: c.x, y: c.y - arm)); path.line(to: NSPoint(x: c.x, y: c.y + arm))
        }
        path.lineWidth = 1.5
        ink(0.55).setStroke()
        path.stroke()
    }

    private func caption(_ s: String, _ r: NSRect) -> CGFloat {
        write(s, Popup.noto(11), 0.45, kern: 2.6, at: NSPoint(x: r.minX, y: r.maxY - 14))
        return r.maxY - 40
    }

    /// its number, title and words (and buttons opening something)
    private func drawTitle(_ r: NSRect) {
        var y = r.maxY - 16
        write(String(format: "%02d", index + 1), Popup.noto(14), 0.5, kern: 3, at: NSPoint(x: r.minX, y: y))
        y -= 10
        y -= wrap(slide.title, Popup.kurale(32), 0.95, x: r.minX, width: r.width, top: y, spacing: 2) + 16
        y -= wrap(slide.words, Popup.kurale(17), 0.8, x: r.minX, width: r.width, top: y, spacing: 6) + 24
        var x = r.minX
        for (name, address) in slide.open {
            let a = NSAttributedString(string: name.uppercased(), attributes: [.font: Popup.noto(12), .foregroundColor: ink(0.95), .kern: 2.6])
            let s = a.size()
            let b = NSRect(x: x, y: y - 34, width: s.width + 40, height: 34)
            ink(0.5).setStroke()
            let path = NSBezierPath(rect: b.insetBy(dx: 0.5, dy: 0.5))
            path.lineWidth = 1
            path.stroke()
            a.draw(at: NSPoint(x: b.midX - s.width / 2, y: b.midY - s.height / 2))
            hits.append((b, { if let url = URL(string: address) { NSWorkspace.shared.open(url) } }))
            x = b.maxX + 14
        }
    }

    /// its parts, a letter each; with none, its first keys large, pressed now and then
    private func drawParts(_ r: NSRect, _ t: CGFloat) {
        if slide.parts.isEmpty {
            var y = caption("KEY", r)
            let keys = slide.keys().first?.0 ?? ""
            let a = NSAttributedString(string: keys, attributes: [.font: Popup.noto(30), .kern: 3])
            let s = a.size()
            let w = min(r.width, s.width + 48), h: CGFloat = 72
            let down = press(t.truncatingRemainder(dividingBy: 2.5), 1.0, 0.4)
            y = min(y, r.midY + h / 2)
            let key = NSRect(x: r.midX - w / 2, y: y - h - 4 * down, width: w, height: h)
            let side = NSBezierPath(roundedRect: NSRect(x: key.minX, y: y - h - 7, width: w, height: h), xRadius: 10, yRadius: 10)
            side.lineWidth = 1.5
            ink(0.25 * (1 - down)).setStroke()
            side.stroke()
            let top = NSBezierPath(roundedRect: key, xRadius: 10, yRadius: 10)
            (down > 0.5 ? ink(0.9) : NSColor(white: 0, alpha: 0.3)).setFill()
            top.fill()
            top.lineWidth = 2
            ink(0.85).setStroke()
            top.stroke()
            NSAttributedString(string: keys, attributes: [.font: Popup.noto(30), .kern: 3, .foregroundColor: down > 0.5 ? Self.dark : ink(0.9)])
                .draw(at: NSPoint(x: key.midX - s.width / 2, y: key.midY - s.height / 2))
            return
        }
        var y = caption("PARTS", r)
        for (letter, what) in slide.parts {
            let b = tag(letter, at: NSPoint(x: r.minX, y: y - 26))
            let width = r.maxX - b.maxX - 14
            let h = wrap(what.uppercased(), Popup.noto(12), 0.75, x: b.maxX + 14, width: width, top: y - 5, spacing: 2, kern: 1.6)
            y -= max(38, h + 18)
        }
    }

    /// its keys, a keycap each and what it does (under it, where there is no room beside)
    private func drawKeys(_ r: NSRect) {
        var y = caption("KEYS", r)
        for (keys, what) in slide.keys() {
            let k = keycap(keys, at: NSPoint(x: r.minX, y: y - 30))
            guard !what.isEmpty else { y -= 42; continue }
            let words = NSAttributedString(string: what.uppercased(), attributes: [.font: Popup.noto(12), .kern: 1.6]).size().width
            if k.maxX + 14 + words <= r.maxX {
                write(what.uppercased(), Popup.noto(12), 0.7, kern: 1.6, at: NSPoint(x: k.maxX + 14, y: y - 22))
                y -= 42
            } else {
                let h = wrap(what.uppercased(), Popup.noto(12), 0.7, x: r.minX, width: r.width, top: y - 38, spacing: 2, kern: 1.6)
                y -= 46 + h
            }
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        hits = []
        let W = bounds.width, H = bounds.height
        let count = GuidePopup.slides.count

        // the top: RE:DESK in its box, the title over a heavy rule
        _ = tag("RE:DESK", at: NSPoint(x: 0, y: H - 34), size: 15)
        write(slide.title.uppercased(), Popup.noto(20), 0.85, kern: 6, at: NSPoint(x: W, y: H - 32), right: true)
        ink(0.85).setFill()
        NSRect(x: W * 0.3, y: H - 44, width: W * 0.7, height: 3).fill()
        ink(0.3).setFill()
        NSRect(x: 0, y: H - 44, width: W * 0.3 - 12, height: 1).fill()

        // the foot: thin lines with the page's number between, the keys to go on, BACK and NEXT
        let footY: CGFloat = 14
        let number = "\(index + 1)"
        let ns = NSAttributedString(string: number, attributes: [.font: Popup.noto(13)]).size()
        write(number, Popup.noto(13), 0.6, at: NSPoint(x: W / 2 - ns.width / 2, y: footY + 2))
        ink(0.3).setFill()
        NSRect(x: W * 0.3, y: footY + 10, width: W * 0.2 - ns.width / 2 - 16, height: 1).fill()
        NSRect(x: W / 2 + ns.width / 2 + 16, y: footY + 10, width: W * 0.2 - ns.width / 2 - 16, height: 1).fill()
        write("←  →  THE PAGES     ESC  CLOSES     \(GuidePopup.key(.guide))  THIS GUIDE", Popup.noto(11), 0.5, kern: 1.4, at: NSPoint(x: 0, y: footY + 3))
        let nextWord = index == count - 1 ? "BEGIN" : "NEXT"
        let nextSize = write(nextWord, Popup.noto(13), 1, kern: 3.2, at: NSPoint(x: W, y: footY + 2), right: true)
        hits.append((NSRect(x: W - nextSize.width - 6, y: footY - 4, width: nextSize.width + 12, height: 26), { [weak self] in self?.popup?.step(1) }))
        let backX = W - nextSize.width - 44
        let backSize = write("BACK", Popup.noto(13), index == 0 ? 0.25 : 0.9, kern: 3.2, at: NSPoint(x: backX, y: footY + 2), right: true)
        hits.append((NSRect(x: backX - backSize.width - 6, y: footY - 4, width: backSize.width + 12, height: 26), { [weak self] in self?.popup?.step(-1) }))

        // the page's cells, laid out its own way (five ways, one page after another), a + at each cell's
        // corners as round the apps' windows: its title and words; what it shows; its parts; its keys
        let t = Self.still.map { CGFloat($0.truncatingRemainder(dividingBy: slide.period)) }
            ?? CGFloat((CACurrentMediaTime() - began).truncatingRemainder(dividingBy: slide.period))
        let grid = NSRect(x: 0, y: footY + 40, width: W, height: H - 64 - footY - 40)
        let cells = Self.layouts[index % Self.layouts.count]
        for (kind, f) in cells {
            let r = NSRect(x: grid.minX + grid.width * f.minX, y: grid.minY + grid.height * f.minY,
                           width: grid.width * f.width, height: grid.height * f.height)
            marks(r)
            let inner = r.insetBy(dx: 30, dy: 28)
            switch kind {
            case .title: drawTitle(inner)
            case .parts: drawParts(inner, t)
            case .keys: drawKeys(inner)
            case .scene:
                let area = r.insetBy(dx: 18, dy: 18)
                var w = area.width, h = w * 9 / 16
                if h > area.height { h = area.height; w = h * 16 / 9 }
                let box = NSRect(x: area.midX - w / 2, y: area.midY - h / 2, width: w, height: h)
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(rect: box).addClip()
                let transform = NSAffineTransform()
                transform.translateX(by: box.minX, yBy: box.minY)
                transform.scale(by: box.width / Pen.size.width)
                transform.concat()
                slide.scene(Pen(t: t))
                NSGraphicsContext.restoreGraphicsState()
            }
        }
        window?.invalidateCursorRects(for: self)
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        hits.first { $0.0.contains(p) }?.1()
    }

    override func resetCursorRects() {
        for (r, _) in hits { addCursorRect(r, cursor: .pointingHand) }
    }
}

// ── the drawing's pen: thin white lines, on a sheet 1600 × 900 ──

func ramp(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat {
    let x = min(1, max(0, (t - a) / max(b - a, 0.0001)))
    return x * x * (3 - 2 * x)
}

func mix(_ a: CGFloat, _ b: CGFloat, _ k: CGFloat) -> CGFloat { a + (b - a) * k }
func mix(_ a: NSPoint, _ b: NSPoint, _ k: CGFloat) -> NSPoint { NSPoint(x: mix(a.x, b.x, k), y: mix(a.y, b.y, k)) }
func mix(_ a: NSRect, _ b: NSRect, _ k: CGFloat) -> NSRect {
    NSRect(x: mix(a.minX, b.minX, k), y: mix(a.minY, b.minY, k), width: mix(a.width, b.width, k), height: mix(a.height, b.height, k))
}

/// a key pressed at `at`: 0 up, 1 down, up again after `hold`
func press(_ t: CGFloat, _ at: CGFloat, _ hold: CGFloat = 0.35) -> CGFloat {
    if t < at - 0.08 || t > at + hold + 0.08 { return 0 }
    return ramp(t, at - 0.08, at) * (1 - ramp(t, at + hold, at + hold + 0.08))
}

final class Pen {
    static let size = NSSize(width: 1600, height: 900)
    static let dark = NSColor(white: 0.08, alpha: 0.92)
    let t: CGFloat
    init(t: CGFloat) { self.t = t }

    func ink(_ a: CGFloat) -> NSColor { NSColor(white: 1, alpha: max(0, min(1, a))) }

    func stroke(_ path: NSBezierPath, _ alpha: CGFloat = 0.8, _ width: CGFloat = 2, dash: [CGFloat]? = nil) {
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        if let dash { path.setLineDash(dash, count: dash.count, phase: 0) }
        ink(alpha).setStroke()
        path.stroke()
    }

    func line(_ a: NSPoint, _ b: NSPoint, _ alpha: CGFloat = 0.8, _ width: CGFloat = 2, dash: [CGFloat]? = nil) {
        let p = NSBezierPath()
        p.move(to: a)
        p.line(to: b)
        stroke(p, alpha, width, dash: dash)
    }

    func box(_ r: NSRect, _ alpha: CGFloat = 0.8, _ width: CGFloat = 2, dash: [CGFloat]? = nil) {
        stroke(NSBezierPath(rect: r), alpha, width, dash: dash)
    }

    func fill(_ r: NSRect, _ alpha: CGFloat) {
        ink(alpha).setFill()
        r.fill()
    }

    func shade(_ r: NSRect, _ alpha: CGFloat) {
        NSColor(white: 0, alpha: max(0, alpha)).setFill()
        r.fill()
    }

    func plus(_ r: NSRect, arm: CGFloat = 10, _ alpha: CGFloat = 0.7, _ width: CGFloat = 2) {
        for c in [NSPoint(x: r.minX, y: r.minY), NSPoint(x: r.maxX, y: r.minY), NSPoint(x: r.minX, y: r.maxY), NSPoint(x: r.maxX, y: r.maxY)] {
            line(NSPoint(x: c.x - arm, y: c.y), NSPoint(x: c.x + arm, y: c.y), alpha, width)
            line(NSPoint(x: c.x, y: c.y - arm), NSPoint(x: c.x, y: c.y + arm), alpha, width)
        }
    }

    func diamond(_ c: NSPoint, _ size: CGFloat, _ alpha: CGFloat, filled: Bool = true) {
        let r = size / 2
        let p = NSBezierPath()
        p.move(to: NSPoint(x: c.x, y: c.y + r)); p.line(to: NSPoint(x: c.x + r, y: c.y))
        p.line(to: NSPoint(x: c.x, y: c.y - r)); p.line(to: NSPoint(x: c.x - r, y: c.y)); p.close()
        if filled { ink(alpha).setFill(); p.fill() } else { stroke(p, alpha, 1.5) }
    }

    func circle(_ c: NSPoint, _ r: CGFloat, _ alpha: CGFloat, _ width: CGFloat = 1.5) {
        stroke(NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), alpha, width)
    }

    /// the screen: a faint frame, a + at each corner
    func screen(_ r: NSRect, _ alpha: CGFloat = 1) {
        box(r, 0.28 * alpha, 2)
        plus(r, arm: 14, 0.55 * alpha, 2)
    }

    /// a Re app's window: its glass, its line, a + at each corner; the focused one's diamond in its top left
    func window(_ r: NSRect, _ alpha: CGFloat = 1, focused: Bool = false, title: Bool = true) {
        guard alpha > 0.01, r.width > 1, r.height > 1 else { return }
        shade(r, 0.22 * alpha)
        box(r, 0.75 * alpha, 2.5)
        plus(r, arm: 9, 0.6 * alpha, 2)
        if title { line(NSPoint(x: r.midX - 28, y: r.maxY - 24), NSPoint(x: r.midX + 28, y: r.maxY - 24), 0.35 * alpha, 2) }
        if focused { diamond(NSPoint(x: r.minX + 22, y: r.maxY - 22), 12, 0.9 * alpha) }
    }

    func text(_ s: String, _ c: NSPoint, _ size: CGFloat, _ alpha: CGFloat, kern: CGFloat = 0, color: NSColor? = nil) {
        let a = NSAttributedString(string: s, attributes: [.font: Popup.noto(size), .foregroundColor: color ?? ink(alpha), .kern: kern])
        let z = a.size()
        a.draw(at: NSPoint(x: c.x - z.width / 2, y: c.y - z.height / 2))
    }

    /// a word written down, letter under letter, from `top`
    func word(_ s: String, top: NSPoint, size: CGFloat = 26, step: CGFloat = 38, _ alpha: CGFloat = 0.8) {
        for (i, ch) in s.enumerated() {
            text(String(ch), NSPoint(x: top.x, y: top.y - step * (CGFloat(i) + 0.5)), size, alpha)
        }
    }

    /// a key on the keyboard, pressed by `down` (0 … 1)
    func key(_ s: String, _ c: NSPoint, down: CGFloat = 0, size: CGFloat = 22) {
        let a = NSAttributedString(string: s, attributes: [.font: Popup.noto(size), .kern: 1])
        let w = max(58, a.size().width + 30), h: CGFloat = 58
        let r = NSRect(x: c.x - w / 2, y: c.y - h / 2 - 5 * down, width: w, height: h)
        // its side under it, as a key stands
        let side = NSBezierPath(roundedRect: NSRect(x: r.minX, y: c.y - h / 2 - 7, width: w, height: h), xRadius: 8, yRadius: 8)
        stroke(side, 0.25 * (1 - down), 1.5)
        let top = NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8)
        if down > 0.5 { ink(0.9).setFill() } else { NSColor(white: 0, alpha: 0.35).setFill() }
        top.fill()
        stroke(top, 0.85, 2)
        text(s, NSPoint(x: r.midX, y: r.midY), size, 0.9, color: down > 0.5 ? Pen.dark : nil)
    }

    /// a part's letter in its black box, a dotted line from it to the part
    func callout(_ s: String, at c: NSPoint, to p: NSPoint, _ alpha: CGFloat = 1) {
        guard alpha > 0.01 else { return }
        line(c, p, 0.55 * alpha, 1.5, dash: [2, 6])
        ink(0.7 * alpha).setFill()
        NSBezierPath(ovalIn: NSRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)).fill()
        let a = NSAttributedString(string: s, attributes: [.font: Popup.noto(20), .kern: 1])
        let w = max(40, a.size().width + 18)
        let r = NSRect(x: c.x - w / 2, y: c.y - 20, width: w, height: 40)
        ink(0.92 * alpha).setFill()
        r.fill()
        text(s, NSPoint(x: r.midX, y: r.midY), 20, 1, color: Pen.dark.withAlphaComponent(0.92 * alpha))
    }

    /// the pointer, and a ring when it clicks (`click` 0 … 1); R beside it for a right click
    func cursor(_ at: NSPoint, click: CGFloat = 0, right: Bool = false) {
        if click > 0.01 { circle(at, 10 + 30 * click, 0.7 * (1 - click * 0.6), 2) }
        let p = NSBezierPath()
        p.move(to: at)
        p.line(to: NSPoint(x: at.x, y: at.y - 34))
        p.line(to: NSPoint(x: at.x + 9, y: at.y - 26))
        p.line(to: NSPoint(x: at.x + 16, y: at.y - 40))
        p.line(to: NSPoint(x: at.x + 21, y: at.y - 37))
        p.line(to: NSPoint(x: at.x + 14, y: at.y - 24))
        p.line(to: NSPoint(x: at.x + 25, y: at.y - 24))
        p.close()
        NSColor(white: 0, alpha: 0.55).setFill()
        p.fill()
        stroke(p, 0.95, 2)
        if right { text("RIGHT", NSPoint(x: at.x + 52, y: at.y - 48), 12, 0.6, kern: 2) }
    }

    /// an arrow along a straight line
    func arrow(_ a: NSPoint, _ b: NSPoint, _ alpha: CGFloat = 0.7, dash: [CGFloat]? = [8, 8]) {
        guard alpha > 0.01 else { return }
        line(a, b, alpha, 2, dash: dash)
        let angle = atan2(b.y - a.y, b.x - a.x)
        let head: CGFloat = 16
        for s in [CGFloat(0.5), -0.5] {
            line(b, NSPoint(x: b.x - head * cos(angle + s), y: b.y - head * sin(angle + s)), alpha, 2)
        }
    }

    /// a turning arrow round `c` (as the turn of a screw on a sheet)
    func turn(_ c: NSPoint, _ r: CGFloat, _ alpha: CGFloat = 0.6) {
        let p = NSBezierPath()
        p.appendArc(withCenter: c, radius: r, startAngle: 120, endAngle: 60, clockwise: false)
        stroke(p, alpha, 2)
        let end = NSPoint(x: c.x + r * cos(.pi / 3), y: c.y + r * sin(.pi / 3))
        line(end, NSPoint(x: end.x + 4, y: end.y + 16), alpha, 2)
        line(end, NSPoint(x: end.x + 16, y: end.y - 4), alpha, 2)
    }

    /// a column of dashes, around `on` the long one
    func dashes(_ c: NSPoint, count: Int, on: CGFloat, _ alpha: CGFloat = 1, step: CGFloat = 22) {
        for i in 0 ..< count {
            let y = c.y + (CGFloat(count - 1) / 2 - CGFloat(i)) * step
            let k = max(0, 1 - abs(CGFloat(i) - on))
            let w = 16 + 18 * k
            ink((0.3 + 0.5 * k) * alpha).setFill()
            NSBezierPath(roundedRect: NSRect(x: c.x - w / 2, y: y - 1.5, width: w, height: 3), xRadius: 1.5, yRadius: 1.5).fill()
        }
    }

    /// a wave across `r`
    func wave(_ r: NSRect, phase: CGFloat, _ alpha: CGFloat = 0.6) {
        let p = NSBezierPath()
        var x = r.minX
        while x <= r.maxX {
            let u = (x - r.minX) / r.width
            let y = r.midY + r.height / 2 * pow(sin(.pi * u), 2) * sin(2 * .pi * 2 * u + phase)
            if x == r.minX { p.move(to: NSPoint(x: x, y: y)) } else { p.line(to: NSPoint(x: x, y: y)) }
            x += 4
        }
        stroke(p, alpha, 2)
    }

    /// lines of words, as text stands in a window (short strokes)
    func lines(_ r: NSRect, count: Int, height: CGFloat = 4, gap: CGFloat = 22, _ alpha: CGFloat = 0.35) {
        for i in 0 ..< count {
            let w = r.width * (i % 3 == 2 ? 0.6 : i % 2 == 0 ? 0.95 : 0.85)
            let y = r.maxY - CGFloat(i) * gap - height
            guard y > r.minY else { break }
            ink(alpha).setFill()
            NSBezierPath(roundedRect: NSRect(x: r.minX, y: y, width: w, height: height), xRadius: height / 2, yRadius: height / 2).fill()
        }
    }
}

// ── the desk as drawn: the screen, the words in its corners, the windows' room ──

enum Sheet {
    static let S = NSRect(x: 80, y: 80, width: 1440, height: 770)
    static let step: CGFloat = 38
    static let leftX = S.minX + 80, rightX = S.maxX - 80
    static let tiles = NSRect(x: S.minX + 170, y: S.minY + 60, width: S.width - 340, height: S.height - 120)
    static let names = ["FILE", "SURF", "TERM", "NOTE"]

    /// where a corner's word begins (0 top left … 3 bottom right)
    static func top(_ slot: Int) -> NSPoint {
        NSPoint(x: slot % 2 == 0 ? leftX : rightX, y: slot < 2 ? S.maxY - 46 : S.minY + 46 + 4 * step)
    }

    /// the windows' places in one of ReDesk's layouts
    static func frames(_ b: Builtin, _ n: Int, _ r: NSRect = tiles, gap: CGFloat = 16) -> [NSRect] {
        var out = Array(repeating: r, count: n)
        func pieces(_ r: NSRect, _ across: Bool, _ shares: [CGFloat]) -> [NSRect] {
            let total = shares.reduce(0, +)
            let room = (across ? r.width : r.height) - gap * CGFloat(shares.count - 1)
            var before: CGFloat = 0
            return shares.enumerated().map { i, s in
                let start = room * before / total + CGFloat(i) * gap
                before += s
                let end = room * before / total + CGFloat(i) * gap
                return across ? NSRect(x: r.minX + start, y: r.minY, width: end - start, height: r.height)
                    : NSRect(x: r.minX, y: r.maxY - end, width: r.width, height: end - start)
            }
        }
        func lay(_ c: Cut, _ r: NSRect) {
            switch c {
            case .window(let i): if out.indices.contains(i) { out[i] = r }
            case .parts(let across, let parts, let shares):
                let rects = pieces(r, across, shares)
                for i in parts.indices { lay(parts[i], rects[i]) }
            }
        }
        lay(b.cut(count: n), r)
        return out
    }

    /// the screen, its four words (each where `at` puts it), the wallpapers' and the desktops' dashes
    static func desk(_ p: Pen, words: Bool = true, at: (Int) -> NSPoint = { top($0) }, wordAlpha: (Int) -> CGFloat = { _ in 0.75 },
                     sides: Bool = true, wallpaper: CGFloat = 0, desktop: CGFloat = 0, sidesTraded: CGFloat = 0) {
        p.screen(S)
        if words {
            for i in 0 ..< 4 { p.word(names[i], top: at(i), wordAlpha(i)) }
        }
        if sides {
            p.dashes(NSPoint(x: mix(rightX, leftX, sidesTraded), y: S.midY), count: 5, on: wallpaper)
            p.dashes(NSPoint(x: mix(leftX, rightX, sidesTraded), y: S.midY), count: 3, on: desktop)
        }
    }

    /// keys pressed together, in a row along the sheet's foot
    static func keys(_ p: Pen, _ k: [String], down: CGFloat, held: CGFloat = 0, y: CGFloat = 36) {
        let gap: CGFloat = 86
        let x0 = 800 - CGFloat(k.count - 1) * gap / 2
        for (i, s) in k.enumerated() {
            p.key(s, NSPoint(x: x0 + CGFloat(i) * gap, y: y), down: i == k.count - 1 ? down : max(down, held))
        }
    }
}

// ── the drawings, one a page ──

enum GuideScenes {
    typealias S = Sheet

    static func welcome(_ p: Pen) {
        let t = p.t
        S.desk(p)
        let f = S.frames(.main, 4)
        let out = 1 - ramp(t, 5.3, 5.9)
        for i in 0 ..< 4 {
            let a = ramp(t, 0.3 + 0.45 * CGFloat(i), 0.8 + 0.45 * CGFloat(i)) * out
            p.window(f[i].insetBy(dx: (1 - a) * 18, dy: (1 - a) * 18), a, focused: i == 0)
        }
        let show = ramp(t, 2.4, 2.9) * out
        p.callout("A", at: NSPoint(x: S.leftX + 120, y: S.S.maxY + 24), to: NSPoint(x: S.leftX + 16, y: S.S.maxY - 70), show)
        p.callout("B", at: NSPoint(x: f[0].midX, y: S.S.maxY + 24), to: NSPoint(x: f[0].midX, y: f[0].maxY - 60), show)
        p.callout("C", at: NSPoint(x: S.rightX - 30, y: S.S.minY - 40), to: NSPoint(x: S.rightX, y: S.S.midY - 50), show)
        p.callout("D", at: NSPoint(x: S.leftX + 30, y: S.S.minY - 40), to: NSPoint(x: S.leftX, y: S.S.midY - 28), show)
    }

    static func calm(_ p: Pen) {
        let t = p.t
        let away = ramp(t, 0.8, 2.2) * (1 - ramp(t, 4.2, 4.9))
        let R = S.S
        p.screen(R)
        // the menu bar going up, the Dock down, the icons fading
        let bar = NSRect(x: R.minX, y: R.maxY - 30 + 30 * away, width: R.width, height: 30)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: R).addClip()
        p.box(bar, 0.6 * (1 - away), 1.5, dash: [6, 6])
        for i in 0 ..< 6 { p.fill(NSRect(x: R.minX + 20 + CGFloat(i) * 60, y: bar.midY - 3, width: 36, height: 6), 0.35 * (1 - away)) }
        let dock = NSRect(x: R.midX - 300, y: R.minY + 14 - 90 * away, width: 600, height: 70)
        p.stroke(NSBezierPath(roundedRect: dock, xRadius: 18, yRadius: 18), 0.6 * (1 - away), 1.5)
        for i in 0 ..< 8 { p.box(NSRect(x: dock.minX + 22 + CGFloat(i) * 72, y: dock.minY + 12, width: 46, height: 46), 0.5 * (1 - away), 1.5) }
        NSGraphicsContext.restoreGraphicsState()
        for i in 0 ..< 5 {
            let r = NSRect(x: R.maxX - 120, y: R.maxY - 130 - CGFloat(i) * 100, width: 56, height: 56)
            p.box(r.insetBy(dx: -8 * away, dy: -8 * away), 0.5 * (1 - away), 1.5)
        }
        let f = S.frames(.main, 3, R.insetBy(dx: 260, dy: 150))
        for (i, r) in f.enumerated() { p.window(r, 0.35 + 0.65 * away, focused: i == 0) }
        p.callout("1", at: NSPoint(x: R.maxX - 250, y: R.maxY - 220), to: NSPoint(x: R.maxX - 120, y: R.maxY - 175))
        p.callout("2", at: NSPoint(x: R.midX, y: R.maxY + 30), to: NSPoint(x: R.midX, y: R.maxY - 15))
        p.callout("3", at: NSPoint(x: R.midX + 400, y: R.minY - 40), to: NSPoint(x: R.midX + 300, y: R.minY + 40))
        p.callout("4", at: NSPoint(x: f[0].minX - 90, y: f[0].midY), to: NSPoint(x: f[0].minX, y: f[0].midY))
    }

    static func open(_ p: Pen) {
        let t = p.t
        let lit = ramp(t, 1.2, 1.4) * (1 - ramp(t, 4.4, 4.9))
        S.desk(p, wordAlpha: { $0 == 0 ? 0.6 + 0.4 * lit : 0.6 })
        let target = S.frames(.main, 1)[0].insetBy(dx: 120, dy: 60)
        let grow = ramp(t, 1.5, 2.6)
        let fade = 1 - ramp(t, 4.3, 4.9)
        if grow > 0 {
            let from = NSRect(x: S.leftX - 20, y: S.top(0).y - 160, width: 40, height: 150)
            p.window(mix(from, target, grow), grow * fade, focused: true)
        }
        let home = NSPoint(x: S.S.midX + 200, y: S.S.midY - 140)
        let word = NSPoint(x: S.leftX + 6, y: S.top(0).y - 60)
        p.cursor(mix(home, word, ramp(t, 0.2, 1.15) * (1 - ramp(t, 3.6, 4.4))), click: press(t, 1.25, 0.2))
        let row = ["F", "S", "T", "N"]
        for (i, k) in row.enumerated() {
            p.key(k, NSPoint(x: 800 - 150 + CGFloat(i) * 100, y: 36), down: i == 0 ? press(t, 1.2) : 0)
        }
        p.callout("A", at: NSPoint(x: S.leftX + 150, y: S.S.maxY + 24), to: NSPoint(x: S.leftX + 18, y: S.top(0).y - 40), fade)
    }

    static func tiling(_ p: Pen) {
        let t = p.t
        S.desk(p)
        let tiled = S.frames(.main, 4)
        let loose = [NSRect(x: 300, y: 380, width: 520, height: 360), NSRect(x: 760, y: 470, width: 440, height: 300),
                     NSRect(x: 520, y: 160, width: 460, height: 280), NSRect(x: 1010, y: 180, width: 300, height: 380)]
        let k = ramp(t, 1.0, 2.2) * (1 - ramp(t, 4.0, 5.2))
        for i in (0 ..< 4).reversed() { p.window(mix(loose[i], tiled[i], k), 1, focused: i == 0) }
        S.keys(p, ["⌘", "."], down: max(press(t, 0.8), press(t, 3.8)))
    }

    static func layouts(_ p: Pen) {
        let t = p.t
        S.desk(p)
        let kinds: [Builtin] = [.main, .grid, .centre, .fibonacci]
        let each: CGFloat = 2
        let i = Int(t / each) % kinds.count
        let j = (i + 1) % kinds.count
        let local = t.truncatingRemainder(dividingBy: each)
        let k = ramp(local, 1.3, 1.9)
        let a = S.frames(kinds[i], 4), b = S.frames(kinds[j], 4)
        for w in (0 ..< 4).reversed() { p.window(mix(a[w], b[w], k), 1, focused: w == 0) }
        S.keys(p, ["⌘", "\((k < 0.5 ? i : j) + 1)"], down: press(local, 1.25))
    }

    static func constructor(_ p: Pen) {
        let t = p.t
        let c = NSRect(x: 300, y: 200, width: 1000, height: 540)
        p.text("LAYOUT 7", NSPoint(x: 800, y: 830), 24, 0.85, kern: 8)
        p.text("⌘7  ·  3 WINDOWS", NSPoint(x: 800, y: 790), 14, 0.5, kern: 3)
        p.box(c, 0.2, 1.5)
        p.plus(c, arm: 12, 0.55)
        let inner = c.insetBy(dx: 16, dy: 16)
        let gap: CGFloat = 12
        // the place cut side by side (a double click), the right one in two (H), its line pulled, then all again
        let cutV = ramp(t, 1.0, 1.6), cutH = ramp(t, 3.0, 3.6)
        let pull = ramp(t, 4.8, 5.8) * (1 - ramp(t, 7.0, 7.6))
        let gone = ramp(t, 7.2, 7.8)
        let split = inner.minX + inner.width * (0.5 + 0.12 * pull)
        let leftW = mix(inner.width, split - inner.minX - gap / 2, cutV * (1 - gone))
        let left = NSRect(x: inner.minX, y: inner.minY, width: leftW, height: inner.height)
        let right = NSRect(x: split + gap / 2, y: inner.minY, width: inner.maxX - split - gap / 2, height: inner.height)
        func place(_ r: NSRect, _ n: Int, _ a: CGFloat, chosen: Bool = false) {
            guard a > 0.01 else { return }
            p.shade(r, 0.2 * a)
            p.box(r, (chosen ? 0.95 : 0.55) * a, chosen ? 2.5 : 2)
            p.text("\(n)", NSPoint(x: r.midX, y: r.midY), 22, 0.5 * a)
        }
        let rest = 1 - gone
        place(left, 1, 1, chosen: t < 1.0)
        let half = right.height / 2 - gap / 2
        let topR = NSRect(x: right.minX, y: mix(right.minY, right.midY + gap / 2, cutH), width: right.width, height: mix(right.height, half, cutH))
        place(topR, 2, cutV * rest, chosen: t > 2.2 && t < 3.2)
        place(NSRect(x: right.minX, y: right.minY, width: right.width, height: half), 3, cutH * rest)
        // the pointer: a double click to cut, then on the line, dragging it
        let atA = NSPoint(x: inner.midX - 160, y: inner.midY + 40)
        let atB = NSPoint(x: right.midX, y: right.midY + 80)
        let atLine = NSPoint(x: split, y: inner.midY - 40)
        var at = atA
        if t > 2.0 { at = mix(atA, atB, ramp(t, 2.0, 2.6)) }
        if t > 4.0 { at = mix(atB, atLine, ramp(t, 4.0, 4.7)) }
        if t > 7.4 { at = mix(at, atA, ramp(t, 7.4, 7.9)) }
        p.cursor(at, click: max(press(t, 0.9, 0.1), press(t, 1.15, 0.1), press(t, 4.75, 1.0) * 0.4))
        S.keys(p, [t < 5 ? "H" : "⌫"], down: max(press(t, 2.9), press(t, 7.1)), y: 46)
        p.callout("A", at: NSPoint(x: c.minX - 80, y: c.midY + 120), to: NSPoint(x: left.minX + 40, y: left.midY + 120))
        p.callout("B", at: NSPoint(x: split, y: c.minY - 50), to: NSPoint(x: split, y: inner.minY + 40), ramp(t, 4.4, 4.8) * (1 - ramp(t, 6.6, 7.0)))
        // the layouts, a dash each, the new one long
        for i in 0 ..< 7 {
            let w: CGFloat = i == 6 ? 34 : 16
            p.fill(NSRect(x: 1180 + CGFloat(i) * 30 - w / 2, y: 140, width: w, height: 3), i == 6 ? 0.8 : 0.3)
        }
        p.callout("C", at: NSPoint(x: 1120, y: 100), to: NSPoint(x: 1170, y: 141))
    }

    static func move(_ p: Pen) {
        let t = p.t
        S.desk(p)
        var f = S.frames(.main, 3)
        // trading: the first and the second change places; resizing: the line between pulled, and back
        let trade = ramp(t, 3.4, 4.4) * (1 - ramp(t, 8.4, 8.9))
        let pull = ramp(t, 6.0, 6.8) * (1 - ramp(t, 7.6, 8.3))
        let dx = 160 * pull
        f[0].size.width += dx
        f[1].origin.x += dx; f[1].size.width -= dx
        f[2].origin.x += dx; f[2].size.width -= dx
        let a = mix(f[0], f[1], trade), b = mix(f[1], f[0], trade)
        let second = t > 1.2 && t < 8.6
        p.window(a, 1, focused: !second)
        p.window(b, 1, focused: second)
        p.window(f[2], 1)
        if t < 2.8 { S.keys(p, ["⌘", "→"], down: press(t, 1.1)) }
        else if t < 5.4 { S.keys(p, ["⌘", "⌥", "→"], down: press(t, 3.3)) }
        else { S.keys(p, ["⌘", "fn", "→"], down: press(t, 5.9)) }
        p.arrow(NSPoint(x: f[0].maxX - 60, y: f[0].midY), NSPoint(x: f[0].maxX + 40, y: f[0].midY), 0.6 * pull)
    }

    static func focus(_ p: Pen) {
        let t = p.t
        let toDesk = ramp(t, 1.0, 1.4) * (1 - ramp(t, 3.4, 3.8))
        S.desk(p, wordAlpha: { _ in 0.6 + 0.35 * toDesk })
        let f = S.frames(.main, 2)
        p.window(f[0], 1 - 0.5 * toDesk, focused: toDesk < 0.5)
        p.window(f[1], 1 - 0.5 * toDesk)
        let deskMark = NSPoint(x: S.S.midX, y: S.S.minY + 28)
        if toDesk > 0.5 { p.diamond(deskMark, 14, 0.9) }
        S.keys(p, ["⌃", "⌥", "F"], down: max(press(t, 0.9), press(t, 3.3)))
        let d = toDesk < 0.5 ? NSPoint(x: f[0].minX + 22, y: f[0].maxY - 22) : deskMark
        p.callout("A", at: NSPoint(x: d.x + 160, y: toDesk < 0.5 ? S.S.maxY + 24 : d.y + 110), to: d)
    }

    static func flush(_ p: Pen) {
        let t = p.t
        let joined = ramp(t, 1.0, 1.8) * (1 - ramp(t, 3.0, 3.6))
        let full = ramp(t, 4.6, 5.4) * (1 - ramp(t, 7.0, 7.7))
        S.desk(p, wordAlpha: { _ in 0.75 * (1 - full * 0.7) })
        let room = mix(S.tiles, S.S.insetBy(dx: 12, dy: 12), full)
        let f = S.frames(.main, 4, room, gap: 16 * (1 - joined))
        if joined > 0.95 {
            p.shade(room, 0.22)
            p.box(room, 0.75, 2.5)
            p.plus(room, arm: 9, 0.6)
            p.diamond(NSPoint(x: room.minX + 22, y: room.maxY - 22), 12, 0.9)
            p.line(NSPoint(x: f[0].maxX, y: room.minY), NSPoint(x: f[0].maxX, y: room.maxY), 0.2, 1)
            for r in f.dropFirst().dropLast() { p.line(NSPoint(x: r.minX, y: r.minY), NSPoint(x: r.maxX, y: r.minY), 0.2, 1) }
        } else {
            for (i, r) in f.enumerated() { p.window(r, 1, focused: i == 0) }
        }
        if t < 4 { S.keys(p, ["⌃", "⌥", "-"], down: max(press(t, 0.9), press(t, 2.9))) }
        else { S.keys(p, ["⌘", "0"], down: max(press(t, 4.5), press(t, 6.9))) }
    }

    static func wallpapers(_ p: Pen) {
        let t = p.t
        let paper = ramp(t, 1.0, 1.6) * (1 - ramp(t, 7.0, 7.8))
        let down = ramp(t, 4.0, 5.2) * (1 - ramp(t, 7.0, 7.8))
        // the wallpaper: lines leaning one way, then the other
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: S.S).addClip()
        var x = S.S.minX - S.S.height
        while x < S.S.maxX {
            p.line(NSPoint(x: x, y: S.S.minY), NSPoint(x: x + S.S.height, y: S.S.maxY), 0.07 * (1 - paper), 1.5)
            p.line(NSPoint(x: x + S.S.height, y: S.S.minY), NSPoint(x: x, y: S.S.maxY), 0.07 * paper, 1.5)
            x += 46
        }
        let f = S.frames(.main, 3)
        for (i, r) in f.enumerated() { p.window(r.offsetBy(dx: 0, dy: 320 * down), 1 - down, focused: i == 0) }
        let other = S.frames(.main, 2)
        for (i, r) in other.enumerated() { p.window(r.offsetBy(dx: 0, dy: -320 * (1 - down)), down, focused: i == 0) }
        NSGraphicsContext.restoreGraphicsState()
        S.desk(p, wallpaper: 1 + paper, desktop: down)
        if t < 3 { S.keys(p, ["⌥", "→"], down: press(t, 0.9)) } else { S.keys(p, ["⌥", "↓"], down: press(t, 3.9)) }
        p.callout("A", at: NSPoint(x: S.rightX - 30, y: S.S.minY - 40), to: NSPoint(x: S.rightX, y: S.S.midY - 50))
        p.callout("B", at: NSPoint(x: S.leftX + 30, y: S.S.minY - 40), to: NSPoint(x: S.leftX, y: S.S.midY - 28))
    }

    /// a piece going from one place to another as the desk's pieces do: it fades drifting a little its way, and
    /// comes in again settling where it goes (its place, how much of it shows)
    static func hop(_ from: NSPoint, _ to: NSPoint, _ k: CGFloat) -> (NSPoint, CGFloat) {
        let drift: CGFloat = 0.08
        if k <= 0 { return (from, 1) }
        if k >= 1 { return (to, 1) }
        if k < 0.5 { return (mix(from, to, drift * k * 2), 1 - k * 2) }
        return (mix(to, from, drift * (2 - k * 2)), k * 2 - 1)
    }

    static func corners(_ p: Pen) {
        let t = p.t
        // FILE taken by ⌃ and 1, round the corners: → ↓ ← ↑, trading places with the word in each
        let moves = [1, 3, 2, 0]
        var maps: [[Int]] = [[0, 1, 2, 3]]
        for to in moves {
            var m = maps.last!
            let other = m.firstIndex(of: to)!
            m[other] = m[0]
            m[0] = to
            maps.append(m)
        }
        let starts: [CGFloat] = [1.0, 2.2, 3.4, 4.6]
        var step = 0
        while step < 4 && t >= starts[step] + 0.6 { step += 1 }
        let k = step < 4 ? ramp(t, starts[step], starts[step] + 0.6) : 1
        let before = maps[step], after = maps[min(step + 1, 4)]
        var places: [NSPoint] = [], alphas: [CGFloat] = []
        for w in 0 ..< 4 {
            let (pt, a) = hop(S.top(before[w]), S.top(after[w]), before[w] == after[w] ? 1 : k)
            places.append(pt)
            alphas.append(a)
        }
        let sides = ramp(t, 6.0, 6.6) * (1 - ramp(t, 8.3, 8.9))
        let wave = ramp(t, 7.0, 7.6) * (1 - ramp(t, 8.3, 8.9))
        S.desk(p, at: { places[$0] }, wordAlpha: { ($0 == 0 ? 0.95 : 0.6) * alphas[$0] }, sides: false)
        // the sides' pieces and the wave, faded across as they trade
        let (l, la) = hop(NSPoint(x: S.leftX, y: S.S.midY), NSPoint(x: S.rightX, y: S.S.midY), sides)
        let (r, ra) = hop(NSPoint(x: S.rightX, y: S.S.midY), NSPoint(x: S.leftX, y: S.S.midY), sides)
        p.dashes(l, count: 3, on: 0, la)
        p.dashes(r, count: 5, on: 0, ra)
        let (w, wa) = hop(NSPoint(x: S.S.midX, y: S.S.minY + 32), NSPoint(x: S.S.midX, y: S.S.maxY - 32), wave)
        p.wave(NSRect(x: w.x - 180, y: w.y - 22, width: 360, height: 44), phase: t * 3, 0.6 * wa)
        for i in 0 ..< 4 {
            let c = S.top(i)
            let n = NSPoint(x: c.x + (i % 2 == 0 ? 60 : -60), y: c.y - 16)
            p.text("\(i + 1)", n, 16, 0.5)
            p.circle(n, 15, 0.35)
        }
        if t < 5.6 {
            let held = ramp(t, 0.4, 0.6) * (1 - ramp(t, 5.3, 5.5))
            let arrows = ["→", "↓", "←", "↑"]
            let n = min(3, max(0, t < 2 ? 0 : t < 3.2 ? 1 : t < 4.4 ? 2 : 3))
            S.keys(p, ["⌃", "1", arrows[n]], down: press(t, starts[n] - 0.05), held: held)
        } else {
            S.keys(p, ["⌃", "⌥", t < 6.8 ? "←" : "↑"], down: max(press(t, 5.9), press(t, 6.9)))
        }
    }

    /// an app's window: its four side buttons (each at an x and its corner's height), its title and its foot,
    /// dashes and shapes on its sides, lines of text in it
    static func app(_ p: Pen, _ W: NSRect, words: [String], xs: [CGFloat]? = nil, alphas: [CGFloat] = [1, 1, 1, 1], titleUp: CGFloat = 0, sides: CGFloat = 0,
                    buttonSize: CGFloat = 1, textSize: CGFloat = 1, lit: Int? = nil) {
        p.window(W, 1, focused: true, title: false)
        let colL = W.minX + 70, colR = W.maxX - 70
        let step = 34 * buttonSize
        for i in 0 ..< 4 {
            let x = xs?[i] ?? (i % 2 == 0 ? colL : colR)
            let word = words[i]
            let h = CGFloat(word.count) * step
            let top = i < 2 ? W.maxY - 70 : W.minY + 70 + h
            p.word(word, top: NSPoint(x: x, y: top), size: 22 * buttonSize, step: step, (lit == i ? 0.95 : 0.7) * alphas[i])
            if lit == i { p.box(NSRect(x: x - 26 * buttonSize, y: top - h - 6, width: 52 * buttonSize, height: h + 12), 0.8, 1.5) }
        }
        let topY = W.maxY - 36, footY = W.minY + 36
        let (tp, ta) = hop(NSPoint(x: W.midX, y: topY), NSPoint(x: W.midX, y: footY), titleUp)
        p.text("QUANTUM", tp, 18 * textSize, 0.85 * ta, kern: 6)
        let (sp, sa) = hop(NSPoint(x: W.midX, y: footY), NSPoint(x: W.midX, y: topY), titleUp)
        p.line(NSPoint(x: W.midX - 120, y: sp.y - 14 * textSize), NSPoint(x: W.midX + 120, y: sp.y - 14 * textSize), 0.35 * sa, 1.5)
        p.text("SEARCH", sp, 14 * textSize, 0.4 * sa, kern: 4)
        let (lp, la) = hop(NSPoint(x: colL, y: 0), NSPoint(x: colR, y: 0), sides)
        let (rp, ra) = hop(NSPoint(x: colR, y: 0), NSPoint(x: colL, y: 0), sides)
        let lx = lp.x, rx = rp.x
        p.dashes(NSPoint(x: lx, y: W.midY), count: 4, on: 1, la)
        for (i, y) in [W.midY + 54, W.midY + 18, W.midY - 18, W.midY - 54].enumerated() {
            let c = NSPoint(x: rx, y: y)
            let o = 0.6 * ra
            switch i {
            case 0: p.diamond(c, 16, o, filled: false)
            case 1: p.box(NSRect(x: c.x - 6, y: c.y - 6, width: 12, height: 12), o, 1.5)
            case 2: p.diamond(c, 13, o, filled: false)
            default: p.circle(c, 7, o)
            }
        }
        p.lines(NSRect(x: W.minX + 190, y: W.minY + 90, width: W.width - 380, height: W.height - 180), count: 16, height: 5 * textSize, gap: 26 * textSize)
    }

    static func inside(_ p: Pen) {
        let t = p.t
        let W = NSRect(x: 230, y: 130, width: 1140, height: 660)
        // ⌃ 2 and ←: NOVA (top right) to the top left, FAVO going there; the title to the foot; the sides traded
        let swap = ramp(t, 1.0, 1.6) * (1 - ramp(t, 8.3, 8.9))
        let title = ramp(t, 3.6, 4.4) * (1 - ramp(t, 8.3, 8.9))
        let sides = ramp(t, 5.8, 6.6) * (1 - ramp(t, 8.3, 8.9))
        let colL = W.minX + 70, colR = W.maxX - 70
        let (a0, al0) = hop(NSPoint(x: colL, y: 0), NSPoint(x: colR, y: 0), swap)
        let (a1, al1) = hop(NSPoint(x: colR, y: 0), NSPoint(x: colL, y: 0), swap)
        app(p, W, words: ["FAVO", "NOVA", "INFO", "TAGS"], xs: [a0.x, a1.x, colL, colR], alphas: [al0, al1, 1, 1],
            titleUp: title, sides: sides, lit: t < 3 ? 1 : nil)
        for (i, c) in [NSPoint(x: W.minX - 44, y: W.maxY - 40), NSPoint(x: W.maxX + 44, y: W.maxY - 40),
                       NSPoint(x: W.minX - 44, y: W.minY + 40), NSPoint(x: W.maxX + 44, y: W.minY + 40)].enumerated() {
            p.text("\(i + 1)", c, 16, 0.5)
            p.circle(c, 15, 0.4)
        }
        let topY = W.maxY - 36, footY = W.minY + 36
        p.callout("A", at: NSPoint(x: W.midX + 330, y: W.maxY + 40), to: NSPoint(x: W.midX + 90, y: mix(topY, footY, title)), ramp(t, 3.0, 3.4))
        p.callout("C", at: NSPoint(x: W.minX + 160, y: W.maxY + 40), to: NSPoint(x: mix(colL, colR, sides), y: W.midY + 34), ramp(t, 5.4, 5.8))
        if t < 3 { S.keys(p, ["⌃", "2", "←"], down: press(t, 0.95), held: ramp(t, 0.4, 0.6) * (1 - ramp(t, 2.4, 2.6))) }
        else if t < 5.4 { S.keys(p, ["⌃", "⌥", "↓"], down: press(t, 3.55)) }
        else { S.keys(p, ["⌃", "⌥", "→"], down: press(t, 5.75)) }
    }

    static func words(_ p: Pen) {
        let t = p.t
        let W = NSRect(x: 330, y: 130, width: 940, height: 660)
        let open = t > 1.3
        let typed = max(0, min(4, Int((t - 2.0) / 0.6) + 1))
        let done = t > 4.6
        let back = t > 6.4
        var word = "INFO"
        if open && !done {
            let letters = String(Array("MIND").prefix(t > 2.0 ? typed : 0))
            word = letters + String(repeating: "·", count: 4 - letters.count)
        } else if done && !back { word = "MIND" }
        app(p, W, words: ["HOME", "NOVA", word, "FULL"], lit: open && !done ? 2 : nil)
        let btn = NSPoint(x: W.minX + 112, y: W.minY + 140)
        p.cursor(mix(NSPoint(x: W.midX, y: W.midY), btn, ramp(t, 0.2, 1.1) * (1 - ramp(t, 5.0, 5.8))), click: press(t, 1.2, 0.2), right: true)
        if open && !done && t > 2.0 {
            let ch = String(Array("MIND")[max(0, typed - 1)])
            S.keys(p, [ch], down: press(t, 2.0 + 0.6 * CGFloat(typed - 1), 0.2))
        }
        p.callout("A", at: NSPoint(x: W.minX - 60, y: W.minY - 40), to: NSPoint(x: btn.x - 14, y: btn.y - 60))
    }

    static func sizes(_ p: Pen) {
        let t = p.t
        let W = NSRect(x: 230, y: 130, width: 1140, height: 660)
        let text = 1 + 0.35 * ramp(t, 1.0, 1.6) * (1 - ramp(t, 3.0, 3.6))
        let buttons = 1 + 0.3 * ramp(t, 5.0, 5.6) * (1 - ramp(t, 7.0, 7.6))
        app(p, W, words: ["HOME", "NOVA", "INFO", "FULL"], buttonSize: buttons, textSize: text)
        if t < 4.4 { S.keys(p, ["⌘", t < 2 ? "=" : "-"], down: max(press(t, 0.9), press(t, 2.9))) }
        else { S.keys(p, ["⌘", "⇧", t < 6 ? "=" : "-"], down: max(press(t, 4.9), press(t, 6.9))) }
        p.callout("A", at: NSPoint(x: W.midX + 200, y: W.maxY + 40), to: NSPoint(x: W.midX, y: W.maxY - 110), 1 - ramp(t, 4.0, 4.4))
        p.callout("B", at: NSPoint(x: W.minX + 200, y: W.maxY + 40), to: NSPoint(x: W.minX + 80, y: W.maxY - 80), ramp(t, 4.0, 4.4))
    }

    static func spacing(_ p: Pen) {
        let t = p.t
        let k = ramp(t, 1.0, 2.0) * (1 - ramp(t, 4.2, 5.2))
        let edge = 80 - 40 * k
        p.screen(S.S)
        let lx = S.S.minX + edge, rx = S.S.maxX - edge
        for x in [lx, rx] { p.line(NSPoint(x: x, y: S.S.minY), NSPoint(x: x, y: S.S.maxY), 0.2, 1, dash: [4, 6]) }
        for i in 0 ..< 4 { p.word(S.names[i], top: NSPoint(x: i % 2 == 0 ? lx : rx, y: S.top(i).y), 0.75) }
        let room = NSRect(x: lx + 90, y: S.tiles.minY, width: rx - lx - 180, height: S.tiles.height)
        let f = S.frames(.main, 3, room)
        for (i, r) in f.enumerated() { p.window(r, 1, focused: i == 0) }
        let a = 0.6 * ramp(t, 0.8, 1.2) * (1 - ramp(t, 2.0, 2.4))
        p.arrow(NSPoint(x: lx + 40, y: S.S.midY), NSPoint(x: lx - 30, y: S.S.midY), a, dash: nil)
        p.arrow(NSPoint(x: rx - 40, y: S.S.midY), NSPoint(x: rx + 30, y: S.S.midY), a, dash: nil)
        S.keys(p, ["fn", t < 3 ? "←" : "→"], down: max(press(t, 0.9), press(t, 4.1)))
    }

    static func dashboard(_ p: Pen) {
        let t = p.t
        let r = NSRect(x: 180, y: 140, width: 1240, height: 660)
        p.box(r, 0.25, 1.5)
        p.plus(r, arm: 12, 0.55)
        for (i, name) in ["PROCESSORS", "MEMORY", "DISK"].enumerated() {
            let x = r.minX + 120 + CGFloat(i) * 400
            p.text(name, NSPoint(x: x + 100, y: r.maxY - 60), 15, 0.6, kern: 4)
            for b in 0 ..< 6 {
                let v = 0.3 + 0.6 * (0.5 + 0.5 * sin(t * 1.6 + CGFloat(b) * 0.9 + CGFloat(i) * 2))
                let bar = NSRect(x: x, y: r.maxY - 130 - CGFloat(b) * 56, width: 200, height: 6)
                p.fill(bar, 0.2)
                p.fill(NSRect(x: bar.minX, y: bar.minY, width: bar.width * v, height: bar.height), 0.75)
            }
        }
        p.wave(NSRect(x: r.minX + 120, y: r.minY + 50, width: 1000, height: 80), phase: t * 2, 0.5)
        S.keys(p, ["⌃", "⌥", "D"], down: press(t, 0.6, 1.5))
    }

    static func settings(_ p: Pen) {
        let t = p.t
        let r = NSRect(x: 220, y: 140, width: 1160, height: 660)
        p.box(r, 0.25, 1.5)
        p.plus(r, arm: 12, 0.55)
        p.text("SETTINGS", NSPoint(x: r.minX + 180, y: r.maxY - 60), 20, 0.85, kern: 8)
        for (i, row) in ["TILE WINDOWS", "ALMOST FULL", "FLUSH", "PLUS MARKS", "INK CURSORS"].enumerated() {
            let y = r.maxY - 140 - CGFloat(i) * 64
            p.text(row, NSPoint(x: r.minX + 180, y: y), 14, 0.65, kern: 3)
            let on = i == 2 ? t.truncatingRemainder(dividingBy: 3) > 1.5 : i % 2 == 0
            p.text(on ? "ON" : "OFF", NSPoint(x: r.minX + 430, y: y), 14, on ? 0.9 : 0.4, kern: 3)
        }
        p.line(NSPoint(x: r.midX, y: r.minY + 40), NSPoint(x: r.midX, y: r.maxY - 40), 0.15, 1)
        p.text("KEYS", NSPoint(x: r.midX + 260, y: r.maxY - 60), 20, 0.85, kern: 8)
        p.text("FLUSH", NSPoint(x: r.midX + 160, y: r.maxY - 160), 14, 0.65, kern: 3)
        p.key(t > 3.0 ? "⌃⌥F" : "⌃⌥-", NSPoint(x: r.midX + 380, y: r.maxY - 160), down: max(press(t, 1.2, 0.2), press(t, 2.9, 0.2)), size: 18)
        p.text("TILING", NSPoint(x: r.midX + 160, y: r.maxY - 250), 14, 0.65, kern: 3)
        p.key("⌘.", NSPoint(x: r.midX + 380, y: r.maxY - 250), size: 18)
        p.cursor(mix(NSPoint(x: r.midX + 120, y: r.midY - 60), NSPoint(x: r.midX + 384, y: r.maxY - 168), ramp(t, 0.2, 1.1)), click: press(t, 1.2, 0.2))
        p.callout("A", at: NSPoint(x: r.midX + 380, y: r.minY + 90), to: NSPoint(x: r.midX + 380, y: r.maxY - 196))
    }

    static func lock(_ p: Pen) {
        let t = p.t
        p.screen(S.S)
        let asking = ramp(t, 1.4, 1.9) * (1 - ramp(t, 5.2, 5.7))
        p.word("UNLOCK", top: NSPoint(x: S.S.midX, y: S.S.midY + 114), size: 26, step: 38, 0.8 * (1 - asking))
        if asking > 0.01 {
            let r = NSRect(x: S.S.midX - 220 * asking, y: S.S.midY - 40, width: 440 * asking, height: 80)
            p.shade(r, 0.3)
            p.plus(r, arm: 10, 0.7 * asking)
            let n = max(0, min(8, Int((t - 2.0) / 0.3)))
            for i in 0 ..< n { p.diamond(NSPoint(x: r.midX - 105 + CGFloat(i) * 30, y: r.midY), 12, 0.9 * asking) }
        }
        p.cursor(mix(NSPoint(x: S.S.midX + 260, y: S.S.midY - 200), NSPoint(x: S.S.midX + 4, y: S.S.midY + 10), ramp(t, 0.3, 1.2)), click: press(t, 1.3, 0.2))
    }

    static func again(_ p: Pen) {
        let t = p.t
        p.turn(NSPoint(x: 800, y: 450), 220, 0.25)
        p.key("⌘", NSPoint(x: 730, y: 450), down: press(t, 1.0, 0.6), size: 40)
        p.key("G", NSPoint(x: 870, y: 450), down: press(t, 1.0, 0.6), size: 40)
    }

    static func coffee(_ p: Pen) {
        let t = p.t
        // a cup, its handle, its saucer, and the steam rising
        let cup = NSBezierPath()
        cup.move(to: NSPoint(x: 660, y: 520))
        cup.line(to: NSPoint(x: 940, y: 520))
        cup.curve(to: NSPoint(x: 800, y: 300), controlPoint1: NSPoint(x: 940, y: 380), controlPoint2: NSPoint(x: 880, y: 300))
        cup.curve(to: NSPoint(x: 660, y: 520), controlPoint1: NSPoint(x: 720, y: 300), controlPoint2: NSPoint(x: 660, y: 380))
        p.stroke(cup, 0.85, 3)
        let handle = NSBezierPath()
        handle.appendArc(withCenter: NSPoint(x: 945, y: 440), radius: 46, startAngle: 100, endAngle: -100, clockwise: true)
        p.stroke(handle, 0.85, 3)
        p.stroke(NSBezierPath(ovalIn: NSRect(x: 600, y: 252, width: 400, height: 46)), 0.5, 2)
        for i in 0 ..< 3 {
            let x0 = 740 + CGFloat(i) * 60
            let s = NSBezierPath()
            let phase = t * 2 * .pi / 4 + CGFloat(i)
            var y: CGFloat = 550
            s.move(to: NSPoint(x: x0 + 12 * sin(phase), y: y))
            while y < 720 {
                y += 6
                s.line(to: NSPoint(x: x0 + 12 * sin(phase + (y - 550) / 30), y: y))
            }
            p.stroke(s, 0.45, 2)
        }
    }
}
