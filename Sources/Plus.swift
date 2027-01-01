import AppKit

/// Plus (an experiment, Settings › Plus marks): the Re apps' windows' corners marked with a thin + (other
/// apps' windows none, though they still hide a corner under them), as a print's
/// crop marks. A clear layer over the windows on each screen, which no click reaches, draws them; the
/// windows' frames are read from the window server, twenty times a second, so the marks follow a window
/// as it moves. A corner under another window has none.
enum PlusMarks {
    private static let key = "plus"
    /// each arm of a +, from its middle, and its line
    static let arm: CGFloat = 7
    static let line: CGFloat = 1.5

    static var on: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set {
            UserDefaults.standard.set(newValue, forKey: key)
            apply()
        }
    }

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

/// The plus grid (⌃⌘=, Settings › Plus grid): over the wallpaper, under the windows and the desk's corners, a
/// + every 8 points across every screen, faint, as a layout grid in a design tool: the measure the buttons,
/// the windows and the gaps between them keep to. Centred on each screen, so both sides end alike. No click
/// reaches it; turned on or off, it fades.
enum PlusGrid {
    private static let key = "plusGrid"
    /// from one + to the next
    static let step: CGFloat = 8
    /// each arm of a +, from its middle, and its line
    static let arm: CGFloat = 2
    static let line: CGFloat = 1
    static let ink = NSColor(white: 1, alpha: 0.09)

    static var on: Bool {
        get { UserDefaults.standard.bool(forKey: key) }
        set {
            UserDefaults.standard.set(newValue, forKey: key)
            apply(fade: true)
        }
    }

    private static var layers: [NSWindow] = []
    private static var watching = false

    /// on or off, as kept; again when the screens change
    static func apply(fade: Bool = false) {
        if !watching {
            watching = true
            NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
                apply()
            }
        }
        let old = layers
        layers = []
        let duration = fade && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.3 : 0
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = duration
            old.forEach { $0.animator().alphaValue = 0 }
        }, completionHandler: { old.forEach { $0.orderOut(nil) } })
        guard on else { return }
        layers = NSScreen.screens.map { screen in
            let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = true
            // over the wallpaper, its blur and noise (the desktop's level and a few above), under the desk's
            // corners and pieces (the icons' level) and every window
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 4)
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
            window.isReleasedWhenClosed = false
            window.contentView = GridView(frame: NSRect(origin: .zero, size: screen.frame.size))
            window.setFrame(screen.frame, display: false)
            window.alphaValue = duration > 0 ? 0 : 1
            window.orderFrontRegardless()
            return window
        }
        if duration > 0 {
            NSAnimationContext.runAnimationGroup { c in
                c.duration = duration
                layers.forEach { $0.animator().alphaValue = 1 }
            }
        }
    }

    private final class GridView: NSView {
        override func draw(_ dirtyRect: NSRect) {
            let step = PlusGrid.step, arm = PlusGrid.arm
            // a + on the middle of the screen, and every step from it
            let x0 = bounds.midX.truncatingRemainder(dividingBy: step), y0 = bounds.midY.truncatingRemainder(dividingBy: step)
            let path = NSBezierPath()
            var x = x0 + ((dirtyRect.minX - x0) / step).rounded(.down) * step
            while x <= dirtyRect.maxX + arm {
                var y = y0 + ((dirtyRect.minY - y0) / step).rounded(.down) * step
                while y <= dirtyRect.maxY + arm {
                    path.move(to: NSPoint(x: x - arm, y: y))
                    path.line(to: NSPoint(x: x + arm, y: y))
                    path.move(to: NSPoint(x: x, y: y - arm))
                    path.line(to: NSPoint(x: x, y: y + arm))
                    y += step
                }
                x += step
            }
            path.lineWidth = PlusGrid.line
            PlusGrid.ink.setStroke()
            path.stroke()
        }
    }
}
