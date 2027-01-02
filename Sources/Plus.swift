import AppKit
import Carbon.HIToolbox

/// Plus, with the plus grid (⌃⌘=): the Re apps' windows' corners marked with a thin + (other
/// apps' windows none, though they still hide a corner under them), as a print's
/// crop marks. A clear layer over the windows on each screen, which no click reaches, draws them; the
/// windows' frames are read from the window server, twenty times a second, so the marks follow a window
/// as it moves. A corner under another window has none.
enum PlusMarks {
    /// each arm of a +, from its middle, and its line
    static let arm: CGFloat = 7
    static let line: CGFloat = 1.5

    /// none now (the plus grid's cells are enough): only its measures (arm, line) still used by the others
    static var on: Bool { false }

    private static var layers: [NSWindow] = []
    private static var timer: Timer?
    private static var marked: [PlusMark] = []
    private static var watching = false

    /// on or off, as kept; again when the screens change
    static func apply() {
        layers.forEach { $0.orderOut(nil) }
        layers = []
        timer?.invalidate()
        timer = nil
        marked = []
        if !watching {
            watching = true
            NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
                if on { apply() }
            }
        }
        guard on else { return }
        layers = NSScreen.screens.map { screen in
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            window.isReleasedWhenClosed = false
            window.contentView = PlusView(frame: NSRect(origin: .zero, size: screen.frame.size))
            window.setFrame(screen.frame, display: false)
            window.orderFrontRegardless()
            return window
        }
        schedule(fast: false)
        refresh()
    }

    /// looked at 30 times a second while windows move, 10 while all stands still; off the main thread, which
    /// moves the windows (the tiling) and must not wait on the window server
    private static var fast = false
    private static var stillSince = Date()
    private static func schedule(fast f: Bool) {
        fast = f
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: f ? 1.0 / 30 : 1.0 / 10, repeats: true) { _ in refresh() }
        RunLoop.main.add(timer!, forMode: .common)
    }

    /// to another desktop: the marks fade away while the windows slide, and come back with them in their places
    private static var paused = 0
    static func pause(for seconds: Double) {
        guard on else { return }
        paused += 1
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.12
            for l in layers { l.animator().alphaValue = 0 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            paused -= 1
            guard paused == 0 else { return }
            refresh()
            NSAnimationContext.runAnimationGroup { c in
                c.duration = 0.3
                for l in layers { l.animator().alphaValue = 1 }
            }
        }
    }

    /// the corners to mark now, each with the arms it keeps (the window server's coordinates: from the
    /// top left of the main screen)
    private static func corners() -> [PlusMark] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return [] }
        let me = ProcessInfo.processInfo.processIdentifier
        // front to back, each with whether it is a Re app's (kept: an app's pid stays its own while it runs)
        func ours(_ pid: Int32) -> Bool {
            if let known = bundles[pid] { return known }
            let is_ = tiledApps.contains(NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "")
            bundles[pid] = is_
            return is_
        }
        let found: [(rect: CGRect, ours: Bool)] = list.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  (info[kCGWindowOwnerPID as String] as? Int32) != me,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.05,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds),
                  rect.width >= 80, rect.height >= 60,
                  let pid = info[kCGWindowOwnerPID as String] as? Int32
            else { return nil }
            return (rect, ours(pid))
        }
        let windows = found.map(\.rect)
        /// which window is seen at a point: the front one there, or none (-1)
        func seen(_ p: CGPoint) -> Int { windows.firstIndex { $0.contains(p) } ?? -1 }

        var marks: [PlusMark] = []
        for rect in found.filter(\.ours).map(\.rect) {
            for p in [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                      CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)]
            where !marks.contains(where: { abs($0.point.x - p.x) < 3 && abs($0.point.y - p.y) < 3 }) {
                // what is seen in the four quarters round it (up is towards the top of the screen)
                let e: CGFloat = 3
                let upRight = seen(CGPoint(x: p.x + e, y: p.y - e)), upLeft = seen(CGPoint(x: p.x - e, y: p.y - e))
                let downLeft = seen(CGPoint(x: p.x - e, y: p.y + e)), downRight = seen(CGPoint(x: p.x + e, y: p.y + e))
                let quarters = [upRight, upLeft, downLeft, downRight]
                let empty = quarters.filter { $0 < 0 }.count
                var arms: PlusMark.Arms = []
                if empty >= 3 {
                    // a window's corner standing free: the whole +
                    arms = .all
                } else if empty == 2 && upRight < 0 && upLeft < 0 {
                    // on the joined windows' top edge, where two meet: only the line between them
                    if downLeft != downRight { arms = [.up, .down] }
                } else if empty == 2 && downLeft < 0 && downRight < 0 {
                    // their bottom edge
                    if upLeft != upRight { arms = [.up, .down] }
                } else if empty == 2 && upLeft < 0 && downLeft < 0 {
                    // their left edge
                    if upRight != downRight { arms = [.left, .right] }
                } else if empty == 2 && upRight < 0 && downRight < 0 {
                    // their right edge
                    if upLeft != downLeft { arms = [.left, .right] }
                } else {
                    // among them: each arm along where two windows (or a window and the desk) meet, none into one
                    if upRight != upLeft { arms.insert(.up) }
                    if upRight != downRight { arms.insert(.right) }
                    if downLeft != downRight { arms.insert(.down) }
                    if upLeft != downLeft { arms.insert(.left) }
                }
                if !arms.isEmpty { marks.append(PlusMark(point: p, arms: arms)) }
            }
        }
        return marks
    }

    /// whether each app (by pid) is a Re app, read on the looking queue only
    private static var bundles: [Int32: Bool] = [:]
    private static let looking = DispatchQueue(label: "redesk.plus", qos: .userInitiated)
    private static var lookingNow = false

    private static func refresh() {
        guard paused == 0, !lookingNow else { return }
        lookingNow = true
        looking.async {
            if bundles.count > 200 { bundles = [:] }
            let points = corners()
            DispatchQueue.main.async {
                lookingNow = false
                guard paused == 0 else { return }
                show(points)
            }
        }
    }

    private static func show(_ points: [PlusMark]) {
        guard points != marked else {
            // nothing moving a while: looked at less often
            if fast && Date().timeIntervalSince(stillSince) > 0.6 { schedule(fast: false) }
            return
        }
        stillSince = Date()
        if !fast { schedule(fast: true) }
        marked = points
        // the window server counts down from the main screen's top; AppKit up from its bottom
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        for layer in layers {
            guard let view = layer.contentView as? PlusView else { continue }
            let origin = layer.frame.origin
            view.marks = points.map { PlusMark(point: CGPoint(x: $0.point.x - origin.x, y: top - $0.point.y - origin.y), arms: $0.arms) }
                .filter { view.bounds.insetBy(dx: -arm, dy: -arm).contains($0.point) }
        }
    }
}

/// A +, with the arms it keeps.
struct PlusMark: Equatable {
    struct Arms: OptionSet, Equatable {
        let rawValue: Int
        static let up = Arms(rawValue: 1), right = Arms(rawValue: 2), down = Arms(rawValue: 4), left = Arms(rawValue: 8)
        static let all: Arms = [.up, .right, .down, .left]
    }
    var point: CGPoint
    var arms: Arms
}

/// The marks on one screen.
final class PlusView: NSView {
    var marks: [PlusMark] = [] {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !marks.isEmpty else { return }
        let path = NSBezierPath()
        let arm = PlusMarks.arm
        for mark in marks {
            // on the pixel grid (three of a Retina screen's), so the line is sharp
            let x = (mark.point.x).rounded() + 0.25, y = (mark.point.y).rounded() - 0.25
            let middle = NSPoint(x: x, y: y)
            // a line through the middle, whole, where both its arms are kept: no seam at the middle
            if mark.arms.contains([.left, .right]) {
                path.move(to: NSPoint(x: x - arm, y: y)); path.line(to: NSPoint(x: x + arm, y: y))
            } else if mark.arms.contains(.left) {
                path.move(to: NSPoint(x: x - arm, y: y)); path.line(to: middle)
            } else if mark.arms.contains(.right) {
                path.move(to: middle); path.line(to: NSPoint(x: x + arm, y: y))
            }
            if mark.arms.contains([.up, .down]) {
                path.move(to: NSPoint(x: x, y: y - arm)); path.line(to: NSPoint(x: x, y: y + arm))
            } else if mark.arms.contains(.up) {
                path.move(to: middle); path.line(to: NSPoint(x: x, y: y + arm))
            } else if mark.arms.contains(.down) {
                path.move(to: NSPoint(x: x, y: y - arm)); path.line(to: middle)
            }
        }
        path.lineWidth = PlusMarks.line
        // in the ink of the desk's words (FILE, SURF…) at rest
        ink(0.45).setStroke()
        path.stroke()
    }
}

/// The plus grid (⌃⌘=, Settings › Plus grid): to see the measure the desk keeps. A + at every corner of the
/// desk's pieces (the corner words, the dashes, the day, the time, the wave…, where their hints frame them),
/// the Re apps' windows' corners marked too (as Plus marks does), and behind them all, faint, the same +
/// over the whole screen at one distance: the one from the screen's edges to the top left piece's corner
/// (a share of it when that is far), so the grid runs through that corner and both edges, and the rest can
/// be seen against it. The pluses as large as the windows' corner marks. Over the wallpaper, under the
/// pieces and every window; no click reaches it; turned on or off, it fades.
enum PlusGrid {
    private static let key = "plusGrid"
    /// shown or put away: the desk's pieces and the windows to their places on it, or back
    static let changed = Notification.Name("ReDeskPlusGridChanged")

    static var on: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set {
            // put away: the windows as they stood on it kept, for this desktop, to stand so again next time
            if !newValue && on { BoardLayouts.keepDesk() }
            UserDefaults.standard.set(newValue, forKey: key)
            // the windows no longer tiled on the board, but put on it by hand; tiled again after, if they were
            if newValue {
                UserDefaults.standard.set(Tiler.shared.on, forKey: "tilingBeforeBoard")
                BoardLayouts.restoreDesk = true
                if Tiler.shared.on { Tiler.shared.on = false }
            } else if UserDefaults.standard.bool(forKey: "tilingBeforeBoard") {
                Tiler.shared.on = true
            }
            apply(fade: true)
            // the windows' corners with it
            PlusMarks.apply()
            // the desk's words and pieces their board size, or as chosen again
            NotificationCenter.default.post(name: DeskScale.changed, object: nil)
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }

    private static var layers: [NSWindow] = []
    private static var revealed = false
    private static var flashEnd: DispatchWorkItem?

    /// The pluses only while something is being moved on the board (a window, a word, a piece): they come
    /// as it is taken up and go as it is let go; not there otherwise, to keep the desk quiet.
    static func reveal(_ shown: Bool) {
        flashEnd?.cancel()
        flashEnd = nil
        guard shown != revealed else { return }
        revealed = shown
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        NSAnimationContext.runAnimationGroup { c in
            c.duration = reduce ? 0 : (shown ? 0.18 : 0.35)
            layers.forEach { $0.animator().alphaValue = shown ? 1 : 0 }
        }
    }

    /// a moment of them (a window resized or traded from the keyboard)
    static func flash() {
        reveal(true)
        let end = DispatchWorkItem { reveal(false) }
        flashEnd = end
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: end)
    }
    private static var watching = false
    private static var timer: Timer?

    /// on or off, as kept; again when the screens change
    static func apply(fade: Bool = false) {
        if !watching {
            watching = true
            NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
                apply()
            }
        }
        timer?.invalidate()
        timer = nil
        let old = layers
        layers = []
        let duration = fade && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.3 : 0
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = duration
            old.forEach { $0.animator().alphaValue = 0 }
        }, completionHandler: { old.forEach { $0.orderOut(nil) } })
        CellPick.apply()
        guard on else { return WindowMagnet.apply() }
        layers = NSScreen.screens.map { screen in
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = true
            // over the wallpaper, under the desk's pieces (just above the icons) and every window
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)))
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
            window.isReleasedWhenClosed = false
            window.contentView = GridView(frame: NSRect(origin: .zero, size: screen.frame.size))
            window.setFrame(screen.frame, display: false)
            // out of sight till something is moved on it
            window.alphaValue = 0
            window.orderFrontRegardless()
            return window
        }
        revealed = false
        refresh()
        WindowMagnet.apply()
        // the pieces move now and then (a column moved, a piece shown or hidden): looked at twice a second
        let t = Timer(timeInterval: 0.5, repeats: true) { _ in refresh() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// each piece of the desk as it stands now, on the screen: a piece on the board, its cells (its block's
    /// lines, a piece being dragged where it will land); another, where it is drawn (its hint's frame)
    private static func pieces() -> [NSRect] {
        NSApp.windows.compactMap { $0 as? DeskWindow }
            .filter { $0.isVisible && $0.alphaValue > 0.01 }
            .compactMap { w in
                if w.onBoard, let screen = w.home ?? w.screen {
                    let b = board(screen.frame)
                    let at = nearestBlock(w.frame, cells: w.gridCells, b)
                    return b.rect(of: CellBlock(col: at.0, row: at.1, across: w.gridCells.across, down: w.gridCells.down))
                }
                let inside = w.hintRect?() ?? w.contentView?.bounds ?? .zero
                guard inside.width > 1, inside.height > 1 else { return nil }
                return inside.offsetBy(dx: w.frame.minX, dy: w.frame.minY).integral
            }
    }

    private static func refresh() {
        let all = pieces()
        for layer in layers {
            guard let view = layer.contentView as? GridView else { continue }
            let screen = layer.frame
            let mine = all.filter { screen.intersects($0) }.map { $0.offsetBy(dx: -screen.minX, dy: -screen.minY) }
            if mine != view.pieces { view.pieces = mine }
        }
    }

    private final class GridView: NSView {
        var pieces: [NSRect] = [] { didSet { needsDisplay = true } }

        /// One board of pluses in square cells, as large as the screen makes them: as many whole cells across
        /// and down as fit it best (each between about 30 and 55 points), so the board runs through all four
        /// edges (what little is left over shared out at both sides alike) and is the same on every side.
        /// None inside a piece's cells; along their edges each + cut to what lies outside them (⊥ at the top, ⊣ at
        /// the left…), whole at their corners.
        override func draw(_ dirtyRect: NSRect) {
            let arm = PlusMarks.arm
            let b = PlusGrid.board(bounds)
            let s = b.side, across = b.across, down = b.down
            // the same room left at the left and the right, at the top and the bottom
            let x0 = b.x0, y0 = b.y0
            let path = NSBezierPath()
            for i in 0...across {
                for j in 0...down {
                    let x = x0 + CGFloat(i) * s, y = y0 + CGFloat(j) * s
                    // each arm kept unless it runs into a piece
                    let arms = [(-1, 0), (1, 0), (0, -1), (0, 1)].filter { d in
                        let q = NSPoint(x: x + CGFloat(d.0) * 3, y: y + CGFloat(d.1) * 3)
                        return !pieces.contains { $0.insetBy(dx: 1, dy: 1).contains(q) }
                    }
                    // on the pixel grid, so the line is sharp (as the windows' marks)
                    let px = x.rounded() + 0.25, py = y.rounded() - 0.25
                    for d in arms {
                        path.move(to: NSPoint(x: px, y: py))
                        path.line(to: NSPoint(x: px + CGFloat(d.0) * arm, y: py + CGFloat(d.1) * arm))
                    }
                }
            }
            path.lineWidth = PlusMarks.line
            ink(0.2).setStroke()
            path.stroke()
        }
    }

    /// The board on a screen (its frame): where its lines run. The desk's pieces and the windows stand on
    /// it: the windows' edges on its lines, the side dashes four cells tall in the middle, the day and the
    /// wave halfway between the two outermost lines at the top and the bottom.
    struct Board {
        let area: NSRect
        let side: CGFloat
        let across: Int, down: Int
        var x0: CGFloat { area.minX + (area.width - CGFloat(across) * side) / 2 }
        var y0: CGFloat { area.minY + (area.height - CGFloat(down) * side) / 2 }
        /// the lines across (from the bottom) and down (from the left)
        func row(_ j: Int) -> CGFloat { y0 + CGFloat(j) * side }
        func column(_ i: Int) -> CGFloat { x0 + CGFloat(i) * side }
        /// the line nearest a place, kept within `least`…`most` (a line further in when the nearest is outside)
        func nearestRow(_ y: CGFloat, least: CGFloat = -.infinity, most: CGFloat = .infinity) -> CGFloat {
            var j = Int(((y - y0) / side).rounded())
            while row(j) < least - 0.5 { j += 1 }
            while row(j) > most + 0.5 { j -= 1 }
            return row(j)
        }
        func nearestColumn(_ x: CGFloat, least: CGFloat = -.infinity, most: CGFloat = .infinity) -> CGFloat {
            var i = Int(((x - x0) / side).rounded())
            while column(i) < least - 0.5 { i += 1 }
            while column(i) > most + 0.5 { i -= 1 }
            return column(i)
        }
        /// a rect with its edges on the nearest lines, within `bounds`
        func snap(_ r: NSRect, within bounds: NSRect) -> NSRect {
            let minX = nearestColumn(r.minX, least: bounds.minX, most: bounds.maxX)
            let maxX = nearestColumn(r.maxX, least: bounds.minX, most: bounds.maxX)
            let minY = nearestRow(r.minY, least: bounds.minY, most: bounds.maxY)
            let maxY = nearestRow(r.maxY, least: bounds.minY, most: bounds.maxY)
            guard maxX - minX >= side, maxY - minY >= side else { return r }
            return NSRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        }
    }

    // ── on the board: where each piece was put, and the windows' room ──

    /// each piece's place, by its name: the column and the row of its top left cell (rows from the top)
    private static var places: [String: [Int]] {
        get { UserDefaults.standard.dictionary(forKey: "plusGridPlaces") as? [String: [Int]] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "plusGridPlaces") }
    }

    /// A piece on the board: its own size, in the middle of its cells (where it was put, or those nearest
    /// where the desk puts it).
    static func place(_ key: String, natural: NSRect, cells: (across: Int, down: Int), on screen: NSScreen) -> NSRect {
        let b = board(screen.frame)
        let at = places[key].flatMap { $0.count == 2 ? ($0[0], $0[1]) : nil } ?? nearestBlock(natural, cells: cells, b)
        let col = min(max(at.0, 0), max(0, b.across - cells.across)), row = min(max(at.1, 0), max(0, b.down - cells.down))
        let block = NSRect(x: b.column(col), y: b.row(b.down - row - cells.down),
                           width: CGFloat(cells.across) * b.side, height: CGFloat(cells.down) * b.side)
        return NSRect(x: block.midX - natural.width / 2, y: block.midY - natural.height / 2,
                      width: natural.width, height: natural.height).integral
    }

    /// A piece let go where it was dragged: kept on the cells nearest it.
    static func drop(_ key: String, at r: NSRect, cells: (across: Int, down: Int), on screen: NSScreen) {
        pieceOverlay.hide()
        // on its nearest free cells; with no room anywhere, where it was
        guard let to = landing(key, at: r, cells: cells, on: screen) else { return }
        places[key] = [to.col, to.row]
    }

    enum Side { case left, right, top, bottom }

    /// the windows' room as set on the board: how many cells in from each side of it (left, top, right, bottom)
    private static var room: [Int]? {
        get { (UserDefaults.standard.array(forKey: "plusGridRoom") as? [Int]).flatMap { $0.count == 4 ? $0 : nil } }
        set { UserDefaults.standard.set(newValue, forKey: "plusGridRoom") }
    }

    /// The windows' room on the board: as set there (its edges pulled), else the desk's own with its edges
    /// on the nearest lines; within what the screen leaves (under the menu bar), at least two cells each way.
    static func area(default r: NSRect, on screen: NSScreen) -> NSRect {
        let b = board(screen.frame), visible = screen.visibleFrame
        guard let c = room else { return b.snap(r, within: visible) }
        var left = c[0], top = c[1], right = c[2], bottom = c[3]
        while b.column(left) < visible.minX - 0.5 { left += 1 }
        while b.column(b.across - right) > visible.maxX + 0.5 { right += 1 }
        while b.row(b.down - top) > visible.maxY + 0.5 { top += 1 }
        while b.row(bottom) < visible.minY - 0.5 { bottom += 1 }
        guard b.across - right - left >= 2, b.down - top - bottom >= 2 else { return b.snap(r, within: visible) }
        return NSRect(x: b.column(left), y: b.row(bottom), width: b.column(b.across - right) - b.column(left),
                      height: b.row(b.down - top) - b.row(bottom))
    }

    /// An outer edge of the windows pulled (`to`: where it is now): the room's side to the nearest line,
    /// kept. Whether it moved.
    static func pullArea(_ side: Side, to: CGFloat, from area: NSRect, on screen: NSScreen) -> Bool {
        let b = board(screen.frame), visible = screen.visibleFrame
        let col = { (x: CGFloat) in Int(((x - b.x0) / b.side).rounded()) }
        let row = { (y: CGFloat) in Int(((y - b.y0) / b.side).rounded()) }
        var c = room ?? [col(area.minX), b.down - row(area.maxY), b.across - col(area.maxX), row(area.minY)]
        let was = c
        switch side {
        case .left: c[0] = min(max(col(to), col(visible.minX + 0.5)), b.across - c[2] - 2)
        case .right: c[2] = min(max(b.across - col(to), b.across - col(visible.maxX - 0.5)), b.across - c[0] - 2)
        case .top: c[1] = min(max(b.down - row(to), b.down - row(visible.maxY - 0.5)), b.down - c[3] - 2)
        case .bottom: c[3] = min(max(row(to), row(visible.minY + 0.5)), b.down - c[1] - 2)
        }
        guard c != was else { return false }
        room = c
        return true
    }

    static func board(_ area: NSRect) -> Board {
        let c = cells(area.size)
        return Board(area: area, side: c.side, across: c.across, down: c.down)
    }

    /// The cells for a screen: their side, and how many across and down. Whole cells across the width, as
    /// many down as come nearest the height; of those the count that leaves least over
    /// down (a cell nearer 85 points when two leave about as little).
    static func cells(_ size: NSSize) -> (side: CGFloat, across: Int, down: Int) {
        var best: (side: CGFloat, across: Int, down: Int, score: CGFloat)?
        for across in 4...60 {
            let side = size.width / CGFloat(across)
            guard side >= 60, side <= 110 else { continue }
            let down = max(1, Int((size.height / side).rounded()))
            let score = abs(size.height - CGFloat(down) * side) + abs(side - 85) * 0.02
            if best == nil || score < best!.score { best = (side, across, down, score) }
        }
        guard let b = best else { return (size.width / 16, 16, max(1, Int(size.height / (size.width / 16)))) }
        // each cut in four: half as far between the pluses, the board as even
        return (b.side / 2, b.across * 2, b.down * 2)
    }
}

/// Where something will land on the plus board while it is dragged: its cells, filled faintly, square, no rim.
final class CellOverlay {
    private final class Fill: NSView {
        override func draw(_ dirtyRect: NSRect) {
            ink(0.16).setFill()
            bounds.fill()
        }
    }

    private let window = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
    private(set) var shown = false

    init(level: NSWindow.Level) {
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = level
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        window.contentView = Fill()
        window.alphaValue = 0
    }

    func show(_ r: NSRect) {
        guard !shown || window.frame != r else { return }
        NSAnimationContext.runAnimationGroup { c in
            c.duration = 0.14
            if shown { window.animator().setFrame(r, display: true) } else { window.setFrame(r, display: true) }
            window.animator().alphaValue = 1
        }
        window.orderFrontRegardless()
        shown = true
    }

    func hide() {
        guard shown else { return }
        shown = false
        NSAnimationContext.runAnimationGroup { $0.duration = 0.15; window.animator().alphaValue = 0 }
    }
}

/// A block of the board's cells: its top left cell (columns from the left, rows from the top) and its size.
struct CellBlock: Equatable {
    var col: Int, row: Int, across: Int, down: Int
    /// too near: over it, or without a free cell between them (every two things on the board one cell apart)
    func overlaps(_ o: CellBlock) -> Bool {
        col < o.col + o.across + 1 && o.col < col + across + 1 && row < o.row + o.down + 1 && o.row < row + down + 1
    }
}

extension PlusGrid.Board {
    /// the block a rect's edges come nearest
    func block(of r: NSRect) -> CellBlock {
        let top = row(down)
        let c0 = Int(((r.minX - x0) / side).rounded()), c1 = Int(((r.maxX - x0) / side).rounded())
        let r0 = Int(((top - r.maxY) / side).rounded()), r1 = Int(((top - r.minY) / side).rounded())
        return CellBlock(col: c0, row: r0, across: max(1, c1 - c0), down: max(1, r1 - r0))
    }
    func rect(of b: CellBlock) -> NSRect {
        NSRect(x: column(b.col), y: row(down - b.row - b.down), width: CGFloat(b.across) * side, height: CGFloat(b.down) * side)
    }
    /// the columns and rows a block may take within `bounds` (what the screen leaves, for a window)
    func span(within bounds: NSRect) -> (cols: ClosedRange<Int>, rows: ClosedRange<Int>) {
        let top = row(down)
        let c0 = Int(((bounds.minX - x0) / side - 0.01).rounded(.up)), c1 = Int(((bounds.maxX - x0) / side + 0.01).rounded(.down))
        let r0 = Int(((top - bounds.maxY) / side - 0.01).rounded(.up)), r1 = Int(((top - bounds.minY) / side + 0.01).rounded(.down))
        return (max(0, c0)...max(max(0, c0), min(across, c1)), max(0, r0)...max(max(0, r0), min(down, r1)))
    }
}

extension PlusGrid {
    /// What takes the board's cells now: the desk's pieces on it and the Re apps' windows, each with its
    /// name (a piece's key) or its window, to leave one out.
    static func taken(on screen: NSScreen, exceptPiece: String? = nil, exceptWindow: AXUIElement? = nil) -> [CellBlock] {
        let b = board(screen.frame)
        let pieces = NSApp.windows.compactMap { $0 as? DeskWindow }
            .filter { $0.isVisible && $0.alphaValue > 0.01 && $0.onBoard && ($0.home ?? $0.screen) == screen }
            .filter { $0.boardKey(on: screen) != exceptPiece }
            .map { w -> CellBlock in
                let at = nearestBlock(w.frame, cells: w.gridCells, b)
                return CellBlock(col: at.0, row: at.1, across: w.gridCells.across, down: w.gridCells.down)
            }
        let windows = WindowMagnet.windows(on: screen)
            .filter { w in exceptWindow.map { !CFEqual($0, w) } ?? true }
            .compactMap { frame(of: $0).map { b.block(of: $0) } }
        return pieces + windows
    }

    static func nearestBlock(_ r: NSRect, cells: (across: Int, down: Int), _ b: Board) -> (Int, Int) {
        let top = b.row(b.down)
        let col = Int(((r.midX - b.x0) / b.side - CGFloat(cells.across) / 2).rounded())
        let row = Int(((top - r.midY) / b.side - CGFloat(cells.down) / 2).rounded())
        return (min(max(col, 0), max(0, b.across - cells.across)), min(max(row, 0), max(0, b.down - cells.down)))
    }

    /// The block as wanted if its cells are free, else the nearest one of its size that is (within the
    /// columns and rows given); none if there is no room for it anywhere.
    static func free(_ want: CellBlock, among taken: [CellBlock], cols: ClosedRange<Int>, rows: ClosedRange<Int>) -> CellBlock? {
        var best: (CellBlock, Int)?
        guard cols.upperBound - want.across >= cols.lowerBound, rows.upperBound - want.down >= rows.lowerBound else { return nil }
        for c in cols.lowerBound...(cols.upperBound - want.across) {
            for r in rows.lowerBound...(rows.upperBound - want.down) {
                let b = CellBlock(col: c, row: r, across: want.across, down: want.down)
                guard !taken.contains(where: { $0.overlaps(b) }) else { continue }
                let d = (c - want.col) * (c - want.col) + (r - want.row) * (r - want.row)
                if best == nil || d < best!.1 { best = (b, d) }
            }
        }
        return best?.0
    }

    /// while a piece is dragged: where it would land (its cells, free of the others')
    static let pieceOverlay = CellOverlay(level: NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow))))

    static func landing(_ key: String, at r: NSRect, cells: (across: Int, down: Int), on screen: NSScreen) -> CellBlock? {
        let b = board(screen.frame)
        let at = nearestBlock(r, cells: cells, b)
        let want = CellBlock(col: at.0, row: at.1, across: cells.across, down: cells.down)
        return free(want, among: taken(on: screen, exceptPiece: key), cols: 0...b.across, rows: 0...b.down)
    }

    static func preview(_ key: String, at r: NSRect, cells: (across: Int, down: Int), on screen: NSScreen) {
        guard let to = landing(key, at: r, cells: cells, on: screen) else { return pieceOverlay.hide() }
        pieceOverlay.show(board(screen.frame).rect(of: to))
    }
}

/// The windows on the plus board (⌃⌘=): not tiled, put by hand, each on its own cells (none over another,
/// nor over the desk's pieces): let go, a window's edges go to the board's nearest lines, or the nearest
/// free cells of its size; while it is dragged they show, filled faintly. ⌘fn arrows resize it a cell at a
/// time, ⌘⌥ arrows trade it with its neighbour that way, place and size (the Re apps' windows, each on the
/// board of the screen it is on, every screen its own).
enum WindowMagnet {
    private static var timer: Timer?
    private static var pressed = false
    private static var before: [(window: AXUIElement, frame: NSRect)] = []
    private static let overlay = CellOverlay(level: .floating)

    static func apply() {
        timer?.invalidate()
        timer = nil
        overlay.hide()
        guard PlusGrid.on, AXIsProcessTrusted() else { return }
        // on it at once: each window to its nearest free cells, on each screen
        // shown again: the windows as they stood on it last on this desktop
        if BoardLayouts.restoreDesk {
            BoardLayouts.restoreDesk = false
            if let kept = BoardLayouts.deskKept() {
                // once the desk's pieces have gone to their cells
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { if PlusGrid.on { BoardLayouts.put(kept, pieces: false) } }
                return startWatching()
            }
        }
        var moves: [(AXUIElement, NSRect, NSRect)] = []
        for screen in NSScreen.screens {
            let b = PlusGrid.board(screen.frame), span = b.span(within: screen.visibleFrame)
            var placed = NSApp.windows.compactMap { $0 as? DeskWindow }
                .filter { $0.isVisible && $0.onBoard && ($0.home ?? $0.screen) == screen }
                .map { w -> CellBlock in
                    let at = PlusGrid.nearestBlock(w.frame, cells: w.gridCells, b)
                    return CellBlock(col: at.0, row: at.1, across: w.gridCells.across, down: w.gridCells.down)
                }
            for w in windows(on: screen) {
                guard let r = frame(of: w) else { continue }
                var want = b.block(of: r)
                want.across = min(want.across, span.cols.count - 1)
                want.down = min(want.down, span.rows.count - 1)
                let to = PlusGrid.free(want, among: placed, cols: span.cols, rows: span.rows) ?? want
                placed.append(to)
                let target = b.rect(of: to).integral
                if target != r { moves.append((w, r, target)) }
            }
        }
        glide(moves)
        startWatching()
    }

    private static func startWatching() {
        let t = Timer(timeInterval: 0.05, repeats: true) { _ in tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// the screen a window (its frame) is on: the one with its middle, else the one it covers most
    static func screen(of r: NSRect) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(NSPoint(x: r.midX, y: r.midY)) }
            ?? NSScreen.screens.max { a, b in
                let x = a.frame.intersection(r), y = b.frame.intersection(r)
                return x.width * x.height < y.width * y.height
            }
    }

    /// the Re apps' windows in sight, on one screen or on any
    static func windows(on only: NSScreen? = nil) -> [AXUIElement] {
        NSWorkspace.shared.runningApplications
            .filter { tiledApps.contains($0.bundleIdentifier ?? "") && !$0.isHidden }
            .flatMap { app -> [AXUIElement] in
                var value: CFTypeRef?
                AXUIElementCopyAttributeValue(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute as CFString, &value)
                return (value as? [AXUIElement]) ?? []
            }
            .filter { w in
                var sub: CFTypeRef?, min: CFTypeRef?
                AXUIElementCopyAttributeValue(w, kAXSubroleAttribute as CFString, &sub)
                AXUIElementCopyAttributeValue(w, kAXMinimizedAttribute as CFString, &min)
                guard sub as? String == kAXStandardWindowSubrole, min as? Bool != true, let r = frame(of: w) else { return false }
                guard let on = screen(of: r) else { return false }
                return only.map { $0 == on } ?? true
            }
    }

    /// a window resized by hand from `was` to `r`: its new cells, the windows it ran into giving way; none if
    /// it cannot be so (a piece in the way: back as it was)
    private static func resized(_ w: AXUIElement, from was: NSRect, to r: NSRect) -> [(AXUIElement, CellBlock)]? {
        guard let screen = screen(of: was) else { return nil }
        let b = PlusGrid.board(screen.frame)
        return push(w, from: b.block(of: was), to: b.block(of: r), on: screen)
    }

    /// where a window at `r` lands: its nearest cells, or the nearest free ones of its size
    private static func landing(_ w: AXUIElement, _ r: NSRect) -> NSRect? {
        guard let screen = screen(of: r) else { return nil }
        let b = PlusGrid.board(screen.frame), span = b.span(within: screen.visibleFrame)
        var want = b.block(of: r)
        want.across = min(want.across, span.cols.count - 1)
        want.down = min(want.down, span.rows.count - 1)
        guard let to = PlusGrid.free(want, among: PlusGrid.taken(on: screen, exceptWindow: w), cols: span.cols, rows: span.rows) else { return nil }
        return b.rect(of: to).integral
    }

    private static func tick() {
        let down = NSEvent.pressedMouseButtons & 1 != 0
        if down {
            if !pressed {
                pressed = true
                before = windows().compactMap { w in frame(of: w).map { (w, $0) } }
                return
            }
            // the one being moved or resized: where it would land
            if let moving = before.first(where: { item in frame(of: item.window).map { !same($0, item.frame) } ?? false }),
               let now = frame(of: moving.window) {
                PlusGrid.reveal(true)
                if sized(moving.frame, now), let screen = screen(of: moving.frame) {
                    // resized: its new cells if the others can give way, else as it was
                    let to = resized(moving.window, from: moving.frame, to: now)?.first?.1
                    overlay.show(to.map { PlusGrid.board(screen.frame).rect(of: $0).integral } ?? moving.frame)
                } else if let to = landing(moving.window, now) {
                    overlay.show(to)
                }
            }
        } else if pressed {
            pressed = false
            overlay.hide()
            PlusGrid.reveal(false)
            let moved = before
            before = []
            // a moment for the window to take its last place, then onto its cells (or back, with no room)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                for item in moved {
                    guard let now = frame(of: item.window), !same(now, item.frame) else { continue }
                    if sized(item.frame, now), let screen = screen(of: item.frame) {
                        if let changes = resized(item.window, from: item.frame, to: now) { glide(changes, on: screen) }
                        else { glide([(item.window, now, item.frame)]) }
                        continue
                    }
                    let to = landing(item.window, now) ?? item.frame
                    glide([(item.window, now, to)])
                }
            }
        }
    }

    /// the window with the keyboard, among them
    private static func focused() -> AXUIElement? {
        var app: CFTypeRef?
        guard AXUIElementCopyAttributeValue(AXUIElementCreateSystemWide(), kAXFocusedApplicationAttribute as CFString, &app) == .success,
              let app else { return nil }
        var win: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app as! AXUIElement, kAXFocusedWindowAttribute as CFString, &win) == .success,
              let win else { return nil }
        let w = win as! AXUIElement
        return windows().first { CFEqual($0, w) }
    }

    /// the desk's pieces on a screen's board, as cells
    static func pieceBlocks(on screen: NSScreen) -> [CellBlock] {
        let b = PlusGrid.board(screen.frame)
        return NSApp.windows.compactMap { $0 as? DeskWindow }
            .filter { $0.isVisible && $0.alphaValue > 0.01 && $0.onBoard && ($0.home ?? $0.screen) == screen }
            .map { w in
                let at = PlusGrid.nearestBlock(w.frame, cells: w.gridCells, b)
                return CellBlock(col: at.0, row: at.1, across: w.gridCells.across, down: w.gridCells.down)
            }
    }

    /// the other windows on a screen, with their cells
    private static func others(on screen: NSScreen, except w: AXUIElement) -> [(window: AXUIElement, block: CellBlock)] {
        let b = PlusGrid.board(screen.frame)
        return windows(on: screen).filter { !CFEqual($0, w) }.compactMap { o in frame(of: o).map { (o, b.block(of: $0)) } }
    }

    /// A window's cells changed from `a` to `to`: any window it now runs into, on the side an edge went out,
    /// gives way by as much (its edge there moved back, two cells each way kept); none over a piece, nor off
    /// the board. What changes, the window itself first; none if it cannot be so.
    static func push(_ w: AXUIElement, from a: CellBlock, to: CellBlock, on screen: NSScreen) -> [(AXUIElement, CellBlock)]? {
        let span = PlusGrid.board(screen.frame).span(within: screen.visibleFrame)
        guard to.across >= 2, to.down >= 2, to.col >= span.cols.lowerBound, to.col + to.across <= span.cols.upperBound,
              to.row >= span.rows.lowerBound, to.row + to.down <= span.rows.upperBound else { return nil }
        let pieces = pieceBlocks(on: screen)
        guard !pieces.contains(where: { $0.overlaps(to) }) else { return nil }
        let all = others(on: screen, except: w)
        var changed: [(AXUIElement, CellBlock)] = [(w, to)]
        for (o, ob) in all where ob.overlaps(to) {
            var nb = ob
            if ob.col >= a.col + a.across {                      // on the right: its left edge back
                nb.col = to.col + to.across + 1; nb.across = ob.col + ob.across - nb.col
            } else if ob.col + ob.across <= a.col {              // on the left: its right edge back
                nb.across = to.col - 1 - ob.col
            } else if ob.row >= a.row + a.down {                 // below: its top down
                nb.row = to.row + to.down + 1; nb.down = ob.row + ob.down - nb.row
            } else if ob.row + ob.down <= a.row {                // above: its foot up
                nb.down = to.row - 1 - ob.row
            } else { return nil }
            guard nb.across >= 2, nb.down >= 2, !pieces.contains(where: { $0.overlaps(nb) }) else { return nil }
            changed.append((o, nb))
        }
        // none of them over another
        let blocks = changed.map(\.1) + all.filter { item in !changed.contains { CFEqual($0.0, item.window) } }.map(\.block)
        for i in blocks.indices { for k in blocks.indices where k > i && blocks[i].overlaps(blocks[k]) { return nil } }
        return changed
    }

    private static func glide(_ changes: [(AXUIElement, CellBlock)], on screen: NSScreen) {
        let b = PlusGrid.board(screen.frame)
        glide(changes.compactMap { w, to in frame(of: w).map { (w, $0, b.rect(of: to).integral) } })
    }

    /// ⌘fn arrows: a border of the window moves a cell that way. With a window against it on that side, its
    /// edge there goes out and that one gives way; else, with one against it on the other side, its edge there
    /// comes in and that one follows; else its right edge (→ further, ← back) or its foot (↓ lower, ↑ higher).
    /// Nothing over a piece, two cells each way kept.
    static func resize(_ direction: Tiler.Direction) {
        guard let w = focused(), let r = frame(of: w), let screen = screen(of: r) else { return }
        let a = PlusGrid.board(screen.frame).block(of: r)
        let near = others(on: screen, except: w).map(\.block)
        let across = { (o: CellBlock) in o.row < a.row + a.down && a.row < o.row + o.down }
        let upDown = { (o: CellBlock) in o.col < a.col + a.across && a.col < o.col + o.across }
        // a neighbour: one free cell between them
        let onLeft = near.contains { $0.col + $0.across + 1 == a.col && across($0) }
        let onRight = near.contains { $0.col == a.col + a.across + 1 && across($0) }
        let above = near.contains { $0.row + $0.down + 1 == a.row && upDown($0) }
        let below = near.contains { $0.row == a.row + a.down + 1 && upDown($0) }
        var to = a
        var follow = false
        switch direction {
        case .right:
            if onRight || !onLeft { to.across += 1 } else { to.col += 1; to.across -= 1; follow = true }
        case .left:
            if onLeft { to.col -= 1; to.across += 1 } else if onRight { to.across -= 1; follow = true } else { to.across -= 1 }
        case .down:
            if below || !above { to.down += 1 } else { to.row += 1; to.down -= 1; follow = true }
        case .up:
            if above { to.row -= 1; to.down += 1 } else if below { to.down -= 1; follow = true } else { to.down -= 1 }
        }
        guard var changes = push(w, from: a, to: to, on: screen) else { return }
        // the edge come in: the neighbour against it that side follows it, a cell bigger
        if follow {
            for (o, ob) in others(on: screen, except: w) {
                var nb = ob
                switch direction {
                case .right where ob.col + ob.across + 1 == a.col && across(ob): nb.across += 1
                case .left where ob.col == a.col + a.across + 1 && across(ob): nb.col -= 1; nb.across += 1
                case .down where ob.row + ob.down + 1 == a.row && upDown(ob): nb.down += 1
                case .up where ob.row == a.row + a.down + 1 && upDown(ob): nb.row -= 1; nb.down += 1
                default: continue
                }
                let rest = changes.map(\.1) + others(on: screen, except: w).filter { !CFEqual($0.window, o) }.map(\.block)
                guard !pieceBlocks(on: screen).contains(where: { $0.overlaps(nb) }), !rest.contains(where: { $0.overlaps(nb) }) else { continue }
                changes.append((o, nb))
            }
        }
        PlusGrid.flash()
        glide(changes, on: screen)
    }

    /// ⌃⌥⌘ arrows: the window a cell that way, its size kept, if those cells are free
    static func move(_ direction: Tiler.Direction) {
        guard let w = focused(), let r = frame(of: w), let screen = screen(of: r) else { return }
        let b = PlusGrid.board(screen.frame), span = b.span(within: screen.visibleFrame)
        var to = b.block(of: r)
        switch direction {
        case .left: to.col -= 1
        case .right: to.col += 1
        case .up: to.row -= 1
        case .down: to.row += 1
        }
        guard to.col >= span.cols.lowerBound, to.col + to.across <= span.cols.upperBound,
              to.row >= span.rows.lowerBound, to.row + to.down <= span.rows.upperBound,
              !PlusGrid.taken(on: screen, exceptWindow: w).contains(where: { $0.overlaps(to) }) else { return NSSound.beep() }
        PlusGrid.flash()
        glide([(w, r, b.rect(of: to).integral)])
    }

    /// ⌘⌥ arrows: the window and its nearest neighbour that way trade places and sizes
    static func trade(_ direction: Tiler.Direction) {
        guard let w = focused(), let r = frame(of: w), let screen = screen(of: r) else { return }
        let others = windows(on: screen).filter { !CFEqual($0, w) }.compactMap { o in frame(of: o).map { (o, $0) } }
        let score = { (o: NSRect) -> CGFloat? in
            let dx = o.midX - r.midX, dy = o.midY - r.midY
            switch direction {
            case .right: return dx > 1 ? dx + 2 * abs(dy) : nil
            case .left: return dx < -1 ? -dx + 2 * abs(dy) : nil
            case .up: return dy > 1 ? dy + 2 * abs(dx) : nil
            case .down: return dy < -1 ? -dy + 2 * abs(dx) : nil
            }
        }
        guard let (o, or) = others.compactMap({ item in score(item.1).map { (item, $0) } }).min(by: { $0.1 < $1.1 })?.0 else { return }
        PlusGrid.flash()
        glide([(w, r, or), (o, or, r)])
    }

    private static var gliding: Timer?

    /// the windows to their places, quick at first and settling softly
    static func glide(_ moves: [(AXUIElement, NSRect, NSRect)]) {
        gliding?.invalidate()
        guard !moves.isEmpty else { return }
        let finish = { for (w, _, to) in moves { setFrame(of: w, to: to, exact: true) } }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return finish() }
        let begin = CACurrentMediaTime(), duration = 0.24
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { timer in
            let p = min((CACurrentMediaTime() - begin) / duration, 1)
            guard p < 1 else { timer.invalidate(); gliding = nil; return finish() }
            let e = CGFloat(1 - pow(1 - p, 4))
            for (w, f, to) in moves {
                setFrame(of: w, to: NSRect(x: f.minX + (to.minX - f.minX) * e, y: f.minY + (to.minY - f.minY) * e,
                                           width: f.width + (to.width - f.width) * e, height: f.height + (to.height - f.height) * e),
                         size: f.size != to.size)
            }
        }
        RunLoop.main.add(t, forMode: .common)
        gliding = t
    }

    /// its size changed, not only its place
    private static func sized(_ a: NSRect, _ b: NSRect) -> Bool { abs(a.width - b.width) >= 2 || abs(a.height - b.height) >= 2 }

    private static func same(_ a: NSRect, _ b: NSRect) -> Bool {
        abs(a.minX - b.minX) < 2 && abs(a.minY - b.minY) < 2 && abs(a.width - b.width) < 2 && abs(a.height - b.height) < 2
    }
}

/// Layouts on the plus board: the windows where they stand on it (and the desk's pieces), kept. Each desktop
/// keeps its own by itself as the board is put away, and stands so again when it is shown; ⌘⌥1…9 keep the
/// board as it is under that number, ⌘1…9 (on the board, in place of the tiling's layouts) put it back.
/// A window is known by its app and its title (the first of that app's not yet placed, with no such title);
/// the windows none names go to the nearest free cells.
enum BoardLayouts {
    /// the board shown anew: this desktop's kept layout wanted
    static var restoreDesk = false

    private typealias Kept = [String: Any]

    private static func number(of screen: NSScreen) -> Int {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.intValue ?? 0
    }

    private static func string(_ w: AXUIElement, _ attribute: String) -> String {
        var v: CFTypeRef?
        AXUIElementCopyAttributeValue(w, attribute as CFString, &v)
        return v as? String ?? ""
    }

    private static func bundle(of w: AXUIElement) -> String {
        var pid: pid_t = 0
        AXUIElementGetPid(w, &pid)
        return NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
    }

    /// the board as it stands now
    private static func now() -> Kept {
        let windows: [[String: Any]] = WindowMagnet.windows().compactMap { w in
            guard let r = frame(of: w), let screen = WindowMagnet.screen(of: r) else { return nil }
            let b = PlusGrid.board(screen.frame).block(of: r)
            return ["app": bundle(of: w), "title": string(w, kAXTitleAttribute), "screen": number(of: screen),
                    "cells": [b.col, b.row, b.across, b.down]]
        }
        return ["windows": windows, "pieces": UserDefaults.standard.dictionary(forKey: "plusGridPlaces") ?? [:]]
    }

    /// the windows (and the pieces, if asked) where the layout has them; the others on free cells near them
    static func put(_ kept: [String: Any], pieces: Bool) {
        if pieces, let places = kept["pieces"] as? [String: [Int]] {
            UserDefaults.standard.set(places, forKey: "plusGridPlaces")
            NotificationCenter.default.post(name: PlusGrid.changed, object: nil)
        }
        var left = WindowMagnet.windows().compactMap { w in frame(of: w).map { (w: w, frame: $0, app: bundle(of: w), title: string(w, kAXTitleAttribute)) } }
        var placed: [NSScreen: [CellBlock]] = [:]
        let pieceBlocks = { (screen: NSScreen) -> [CellBlock] in
            let b = PlusGrid.board(screen.frame)
            return NSApp.windows.compactMap { $0 as? DeskWindow }
                .filter { $0.isVisible && $0.onBoard && ($0.home ?? $0.screen) == screen }
                .map { w in
                    let at = PlusGrid.nearestBlock(w.frame, cells: w.gridCells, b)
                    return CellBlock(col: at.0, row: at.1, across: w.gridCells.across, down: w.gridCells.down)
                }
        }
        for screen in NSScreen.screens { placed[screen] = pieceBlocks(screen) }
        var moves: [(AXUIElement, NSRect, NSRect)] = []
        for entry in kept["windows"] as? [[String: Any]] ?? [] {
            guard let app = entry["app"] as? String, let c = entry["cells"] as? [Int], c.count == 4 else { continue }
            let title = entry["title"] as? String ?? ""
            guard let i = left.firstIndex(where: { $0.app == app && $0.title == title }) ?? left.firstIndex(where: { $0.app == app }) else { continue }
            let win = left.remove(at: i)
            let screen = NSScreen.screens.first { number(of: $0) == entry["screen"] as? Int } ?? NSScreen.screens.first!
            let b = PlusGrid.board(screen.frame), span = b.span(within: screen.visibleFrame)
            let want = CellBlock(col: c[0], row: c[1], across: min(c[2], span.cols.count - 1), down: min(c[3], span.rows.count - 1))
            let to = PlusGrid.free(want, among: placed[screen] ?? [], cols: span.cols, rows: span.rows) ?? want
            placed[screen, default: []].append(to)
            moves.append((win.w, win.frame, b.rect(of: to).integral))
        }
        for win in left {
            guard let screen = WindowMagnet.screen(of: win.frame) else { continue }
            let b = PlusGrid.board(screen.frame), span = b.span(within: screen.visibleFrame)
            var want = b.block(of: win.frame)
            want.across = min(want.across, span.cols.count - 1)
            want.down = min(want.down, span.rows.count - 1)
            let to = PlusGrid.free(want, among: placed[screen] ?? [], cols: span.cols, rows: span.rows) ?? want
            placed[screen, default: []].append(to)
            moves.append((win.w, win.frame, b.rect(of: to).integral))
        }
        WindowMagnet.glide(moves.filter { $0.1 != $0.2 })
    }

    // ── each desktop's own, kept as the board is put away ──

    private static var desks: [String: Any] {
        get { UserDefaults.standard.dictionary(forKey: "boardDesks") ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "boardDesks") }
    }

    static func keepDesk() {
        guard AXIsProcessTrusted() else { return }
        desks[String(Desktops.shared.current)] = now()
    }

    static func deskKept() -> [String: Any]? { desks[String(Desktops.shared.current)] as? [String: Any] }

    // ── by number ──

    private static var slots: [String: Any] {
        get { UserDefaults.standard.dictionary(forKey: "boardLayouts") ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "boardLayouts") }
    }

    /// ⌘⌥ and a number: the board as it is kept under it (the windows' cells lit a moment, to say so)
    static func save(_ n: Int) {
        guard PlusGrid.on, AXIsProcessTrusted() else { return NSSound.beep() }
        slots[String(n)] = now()
        let lit = WindowMagnet.windows().compactMap { frame(of: $0) }.map { r -> CellOverlay in
            let o = CellOverlay(level: .floating)
            o.show(r)
            return o
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            lit.forEach { $0.hide() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { _ = lit }
        }
    }

    /// ⌘ and a number, on the board: the layout kept under it, or a beep
    static func recall(_ n: Int) {
        guard let kept = slots[String(n)] as? [String: Any] else { return NSSound.beep() }
        put(kept, pieces: true)
    }
}

/// Cells picked on the plus board, for a new window: dragged out on the bare desktop (where the Finder would
/// draw its box), the cells it covers show, the pluses with them; with the mouse still held, a Re app's
/// letter (F ReFile, S ReSurf, T ReTerm, N ReNote) opens a new window of it on those cells (the app opened
/// first if it is not running). Let go without a letter, or Esc: nothing. Cells others take, or fewer than
/// two each way: a beep.
enum CellPick {
    private static var monitors: [Any] = []
    private static var start: NSPoint?
    private static var screen: NSScreen?
    private(set) static var picked: NSRect?
    /// picking now (a key then goes to it, not to the app in front)
    static var active: Bool { picked != nil }
    private static let overlay = CellOverlay(level: NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow))))

    /// watched while the board is shown
    static func apply() {
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors = []
        end()
        guard PlusGrid.on else { return }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp], handler: { e in
            switch e.type {
            case .leftMouseDown: down()
            case .leftMouseDragged: dragged()
            case .leftMouseUp: end()
            default: break
            }
        }) { monitors.append(m) }
    }

    /// pressed on the bare desktop: no window of anyone's over that point but the desktop's own
    private static func down() {
        end()
        let p = NSEvent.mouseLocation
        guard let main = NSScreen.screens.first,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return }
        let me = ProcessInfo.processInfo.processIdentifier
        let cg = CGPoint(x: p.x, y: main.frame.maxY - p.y)
        for w in list {
            guard (w[kCGWindowOwnerPID as String] as? pid_t) != me,
                  (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.01,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat],
                  CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0).contains(cg) else { continue }
            // the first one there, front to back: the desktop's (below every window), or something else
            guard (w[kCGWindowLayer as String] as? Int ?? 0) < 0 else { return }
            break
        }
        start = p
        screen = NSScreen.screens.first { $0.frame.contains(p) }
    }

    private static func dragged() {
        guard let s = start, let screen else { return }
        let p = NSEvent.mouseLocation
        guard picked != nil || hypot(p.x - s.x, p.y - s.y) > 6 else { return }
        let b = PlusGrid.board(screen.frame), span = b.span(within: screen.visibleFrame)
        let top = b.row(b.down)
        let cols = [s.x, p.x].map { ($0 - b.x0) / b.side }, rows = [s.y, p.y].map { (top - $0) / b.side }
        let c0 = max(span.cols.lowerBound, Int(cols.min()!.rounded(.down))), c1 = min(span.cols.upperBound, Int(cols.max()!.rounded(.up)))
        let r0 = max(span.rows.lowerBound, Int(rows.min()!.rounded(.down))), r1 = min(span.rows.upperBound, Int(rows.max()!.rounded(.up)))
        guard c1 > c0, r1 > r0 else { return }
        let r = b.rect(of: CellBlock(col: c0, row: r0, across: c1 - c0, down: r1 - r0)).integral
        picked = r
        PlusGrid.reveal(true)
        overlay.show(r)
    }

    /// let go, or done: the cells and the pluses go
    static func end() {
        if picked != nil {
            overlay.hide()
            PlusGrid.reveal(false)
        }
        picked = nil
        start = nil
    }

    /// the app a key's letter names (its corner word's first letter, as it comes: F S T N)
    static func corner(for key: Int) -> Corner? {
        let letters = [kVK_ANSI_F: "F", kVK_ANSI_S: "S", kVK_ANSI_T: "T", kVK_ANSI_N: "N"]
        guard let l = letters[key] else { return nil }
        return corners.first { $0.name.hasPrefix(l) }
    }

    /// a new window of that app on the picked cells
    static func open(_ corner: Corner) {
        guard let r = picked, let screen else { return }
        let b = PlusGrid.board(screen.frame)
        let block = b.block(of: r)
        end()
        guard block.across >= 2, block.down >= 2,
              !PlusGrid.taken(on: screen).contains(where: { $0.overlaps(block) }) else { return NSSound.beep() }
        let before = Set(WindowMagnet.windows().compactMap { Desktops.number(of: $0) })
        if NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == corner.bundle }) {
            DistributedNotificationCenter.default().postNotificationName(
                Notification.Name("com.artursavytskyi.re.open"),
                object: "\(corner.bundle) \(Int(r.minX)) \(Int(r.minY)) \(Int(r.width)) \(Int(r.height))", deliverImmediately: true)
        } else {
            ReDesk.open(corner)
        }
        // the new window, when it shows, on those cells (the app's own first window, if it was just opened)
        var tries = 0
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { t in
            tries += 1
            if tries > 80 { return t.invalidate() }
            guard let w = WindowMagnet.windows().first(where: { w in
                Desktops.number(of: w).map { !before.contains($0) } ?? false
            }) else { return }
            t.invalidate()
            if let now = frame(of: w), now != r { setFrame(of: w, to: r, exact: true) }
        }
    }
}
