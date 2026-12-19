import AppKit
import Carbon.HIToolbox

// ── the layouts: ReDesk's arrangements and one's own, seen, made and changed in a popup (⌘L) ──
// An arrangement is one of those ReDesk comes with (Builtin: for any number of windows) or one's own: a
// tree of cuts, a window's place or parts side by side or one above another, each with its share. One's own
// is made from a single place, cut and cut again; more windows than it has places share its last one, fewer
// leave the last places out. The list is kept (UserDefaults "layouts"), nine at most: ⌘1…⌘9, each its number.

/// One's own layout: a window's place, or parts side by side (`across`) or one above another, with shares.
indirect enum Tree: Codable, Equatable {
    case leaf
    case split(across: Bool, parts: [Tree], shares: [Double])

    var leaves: Int {
        switch self {
        case .leaf: return 1
        case .split(_, let parts, _): return parts.reduce(0) { $0 + $1.leaves }
        }
    }

    /// as a builtin's cut is: the windows in the places in order
    init(_ cut: Cut) {
        switch cut {
        case .window: self = .leaf
        case .parts(let across, let parts, let shares): self = .split(across: across, parts: parts.map(Tree.init), shares: shares.map(Double.init))
        }
    }

    /// the cut for `n` windows: more than its places share the last one (cut the other way), fewer leave the
    /// last places out
    func cut(count n: Int) -> Cut {
        let k = leaves
        var next = 0
        func build(_ t: Tree, _ spare: Bool) -> Cut? {
            switch t {
            case .leaf:
                let i = next
                next += 1
                guard i < n else { return nil }
                if i == k - 1 && n > k {
                    let rest = (i ..< n).map(Cut.window)
                    return .parts(across: spare, rest, shares: Array(repeating: 1, count: rest.count))
                }
                return .window(i)
            case .split(let across, let parts, let shares):
                var cuts: [Cut] = [], kept: [CGFloat] = []
                for (p, share) in zip(parts, shares) {
                    if let c = build(p, !across) { cuts.append(c); kept.append(CGFloat(share)) }
                }
                if cuts.isEmpty { return nil }
                if cuts.count == 1 { return cuts[0] }
                return .parts(across: across, cuts, shares: kept)
            }
        }
        return build(self, true) ?? .window(0)
    }

    /// each place's path, in order (the parts' indexes down to it)
    var leafPaths: [[Int]] {
        switch self {
        case .leaf: return [[]]
        case .split(_, let parts, _): return parts.enumerated().flatMap { i, t in t.leafPaths.map { [i] + $0 } }
        }
    }

    func at(_ path: [Int]) -> Tree {
        guard let f = path.first, case .split(_, let parts, _) = self else { return self }
        return parts[f].at(Array(path.dropFirst()))
    }

    func replacing(_ path: [Int], with t: Tree) -> Tree {
        guard let f = path.first, case .split(let across, var parts, let shares) = self else { return t }
        parts[f] = parts[f].replacing(Array(path.dropFirst()), with: t)
        return .split(across: across, parts: parts, shares: shares)
    }

    /// a split of one is that one; a split inside one cut the same way joins it (its shares kept)
    func tidy() -> Tree {
        guard case .split(let across, let parts, let shares) = self else { return self }
        var out: [Tree] = [], outShares: [Double] = []
        for (t, share) in zip(parts.map { $0.tidy() }, shares) {
            if case .split(let a2, let p2, let s2) = t, a2 == across {
                let sum = s2.reduce(0, +)
                for (t2, sh2) in zip(p2, s2) { out.append(t2); outShares.append(share * sh2 / sum) }
            } else {
                out.append(t)
                outShares.append(share)
            }
        }
        if out.count == 1 { return out[0] }
        return .split(across: across, parts: out, shares: outShares)
    }

    /// place `i` cut in two, side by side or one above the other
    func cutting(_ i: Int, across: Bool) -> Tree {
        let paths = leafPaths
        guard paths.indices.contains(i) else { return self }
        return replacing(paths[i], with: .split(across: across, parts: [.leaf, .leaf], shares: [1, 1])).tidy()
    }

    /// place `i` taken out, its neighbours taking its room
    func removing(_ i: Int) -> Tree? {
        let paths = leafPaths
        guard paths.count > 1, paths.indices.contains(i) else { return nil }
        let path = paths[i]
        let parentPath = Array(path.dropLast())
        guard case .split(let across, var parts, var shares) = at(parentPath), let last = path.last else { return nil }
        parts.remove(at: last)
        shares.remove(at: last)
        return replacing(parentPath, with: .split(across: across, parts: parts, shares: shares)).tidy()
    }

    /// the split at `path`, its parts' shares
    func sharing(_ path: [Int], _ shares: [Double]) -> Tree {
        guard case .split(let across, let parts, _) = at(path), parts.count == shares.count else { return self }
        return replacing(path, with: .split(across: across, parts: parts, shares: shares))
    }

    /// place `i` a little bigger that way (its edge on that side moved out), from the neighbour there
    func growing(_ i: Int, across: Bool, after: Bool) -> Tree? {
        let paths = leafPaths
        guard paths.indices.contains(i) else { return nil }
        let path = paths[i]
        for depth in stride(from: path.count - 1, through: 0, by: -1) {
            let parent = Array(path.prefix(depth))
            guard case .split(let a, let parts, var shares) = at(parent), a == across else { continue }
            let c = path[depth]
            let n = after ? c + 1 : c - 1
            guard parts.indices.contains(n) else { continue }
            let total = shares.reduce(0, +)
            let step = total * 0.05, least = total * 0.1
            let moved = min(step, shares[n] - least)
            guard moved > 0 else { return nil }
            shares[c] += moved
            shares[n] -= moved
            return sharing(parent, shares)
        }
        return nil
    }
}

struct Plan: Codable, Equatable {
    var id: String
    var name: String
    /// one ReDesk comes with, as it comes (nil: one's own, its tree)
    var builtin: String?
    var tree: Tree?
}

/// The layouts, in their order, kept.
enum Plans {
    static let key = "layouts"

    static var all: [Plan] {
        get {
            if let data = UserDefaults.standard.data(forKey: key), let list = try? JSONDecoder().decode([Plan].self, from: data), !list.isEmpty {
                return list
            }
            return Builtin.allCases.map { Plan(id: $0.rawValue, name: $0.title, builtin: $0.rawValue, tree: nil) }
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) { UserDefaults.standard.set(data, forKey: key) }
            Tiler.shared.plansChanged()
        }
    }

    static func update(_ plan: Plan) {
        var list = all
        if let i = list.firstIndex(where: { $0.id == plan.id }) { list[i] = plan } else { list.append(plan) }
        all = list
    }
}

/// Where the windows go: one of the layouts. The first window is the main one.
struct Arrangement: Equatable {
    let plan: Plan

    init(_ plan: Plan) { self.plan = plan }
    init?(rawValue: String) {
        guard let p = Plans.all.first(where: { $0.id == rawValue }) else { return nil }
        plan = p
    }

    var rawValue: String { plan.id }
    var title: String { plan.name }
    static var allCases: [Arrangement] { Plans.all.map(Arrangement.init) }
    static var first: Arrangement { allCases[0] }

    var builtin: Builtin? { plan.builtin.flatMap(Builtin.init(rawValue:)) }
    /// One at a Time: each window fills the whole area, the focused one on top
    var stacks: Bool { builtin?.stacks ?? false }

    func cut(count: Int) -> Cut {
        if let b = builtin { return b.cut(count: count) }
        return (plan.tree ?? .leaf).cut(count: count)
    }

    /// Every window's place. One at a Time and Full Screen: every window fills the area (Full Screen's is the
    /// whole screen under the menu bar, which then shows the apps: AppMenuBar); the focused one is on top.
    func frames(count: Int, in area: NSRect, shares: Shares = [:]) -> [NSRect] {
        guard count > 0 else { return [] }
        if stacks { return Array(repeating: area, count: count) }
        var out = Array(repeating: area, count: count)
        func lay(_ cut: Cut, _ r: NSRect, _ path: String) {
            switch cut {
            case .window(let i): out[i] = r
            case .parts(let across, let parts, let given):
                let rects = pieces(r, across: across, shares[path].flatMap { $0.count == given.count ? $0 : nil } ?? given)
                for i in parts.indices { lay(parts[i], rects[i], path + "/\(i)") }
            }
        }
        lay(cut(count: count), area, "")
        return out
    }
}

// ── the popup ──

final class LayoutsPopup: Popup {
    static let shared = LayoutsPopup(width: 980)
    private let board = PlanBoard()

    override func width(on screen: NSRect) -> CGFloat { min(980, screen.width - 160) }
    override func build() -> NSView { board }

    override func show() {
        board.start()
        super.show()
        makeFirstResponder(board)
    }
}

/// The layouts one after another, as slides: the one shown drawn as the screen with its windows' places.
/// A place is chosen with a click (Tab the next); cut in two with a double click (along its longer side, ⌥ the
/// other way) or V (side by side) / H (one above the other); taken out with ⌫; made bigger that way with ⇧ and
/// an arrow; the lines between them dragged. ← → the other layouts (⌘⇧← ⌘⇧→ this one moved among them), ↑ ↓ how many windows a builtin is shown
/// with, N a new one, ⇧⌫ this one deleted, ↩ this one used, Esc closes. A builtin changed becomes one's own
/// (as it is shown). Every change kept at once, and the windows tiled by it again if it is the one in use.
final class PlanBoard: NSView, NSTextFieldDelegate {
    static let most = 9
    /// the name being typed anew (R, or a double click on it)
    private var naming: NSTextField?
    static let height: CGFloat = 620
    private var shown = 0
    private var selected: Int?
    private var hover: Int?
    /// how many windows a builtin is shown with
    private var count = 4
    /// a line being dragged: the split's path, which line, its parts' room, which way
    private var drag: (path: [Int], line: Int, room: NSRect, across: Bool, shares: [Double])?

    private var plans: [Plan] { Plans.all }
    /// the layout shown (as a line is being dragged, the one waiting to be kept)
    private var plan: Plan { if let pending { return pending }; let p = plans; return p[min(shown, p.count - 1)] }

    override init(frame: NSRect) {
        super.init(frame: frame)
        heightAnchor.constraint(equalToConstant: Self.height).isActive = true
    }

    required init?(coder: NSCoder) { nil }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func start() {
        endNaming(keep: false)
        shown = plans.firstIndex(where: { $0.id == Tiler.shared.arrangement.rawValue }) ?? 0
        selected = nil
        hover = nil
        needsDisplay = true
    }

    // ── where things are ──

    private var canvas: NSRect {
        let screen = NSScreen.main?.frame.size ?? NSSize(width: 16, height: 10)
        let ratio = screen.width / max(screen.height, 1)
        let maxW = bounds.width - 80, maxH: CGFloat = 380
        let w = min(maxW, maxH * ratio), h = w / ratio
        return NSRect(x: bounds.midX - w / 2, y: bounds.maxY - 104 - h, width: w, height: h)
    }

    private var arrangement: Arrangement { Arrangement(plan) }
    private var isOwn: Bool { plan.builtin == nil }
    private var places: Int { isOwn ? (plan.tree ?? .leaf).leaves : arrangement.stacks ? 3 : count }

    private func pieces(_ r: NSRect, across: Bool, _ shares: [CGFloat], gap: CGFloat = 8) -> [NSRect] {
        let total = max(shares.reduce(0, +), 0.0001)
        let room = (across ? r.width : r.height) - gap * CGFloat(shares.count - 1)
        var before: CGFloat = 0
        return shares.enumerated().map { i, share in
            let start = room * before / total + CGFloat(i) * gap
            before += share
            let end = room * before / total + CGFloat(i) * gap
            return across ? NSRect(x: r.minX + start, y: r.minY, width: end - start, height: r.height)
                : NSRect(x: r.minX, y: r.maxY - end, width: r.width, height: end - start)
        }
    }

    /// the places as drawn, and the lines between them (one's own: to drag)
    private func layout() -> (cells: [NSRect], lines: [(path: [Int], line: Int, room: NSRect, across: Bool, at: NSRect)]) {
        let area = canvas.insetBy(dx: 10, dy: 10)
        if arrangement.stacks {
            let cells = (0 ..< 3).map { k in area.insetBy(dx: 40, dy: 30).offsetBy(dx: CGFloat(k - 1) * 18, dy: CGFloat(1 - k) * 14) }
            return (cells, [])
        }
        var cells = Array(repeating: area, count: places)
        var lines: [(path: [Int], line: Int, room: NSRect, across: Bool, at: NSRect)] = []
        func lay(_ cut: Cut, _ r: NSRect, _ path: [Int]) {
            switch cut {
            case .window(let i): if cells.indices.contains(i) { cells[i] = r }
            case .parts(let across, let parts, let shares):
                let rects = pieces(r, across: across, shares)
                for i in parts.indices { lay(parts[i], rects[i], path + [i]) }
                for i in 0 ..< max(0, rects.count - 1) {
                    let a = rects[i], b = rects[i + 1]
                    let at = across ? NSRect(x: a.maxX - 2, y: r.minY, width: b.minX - a.maxX + 4, height: r.height)
                        : NSRect(x: r.minX, y: b.maxY - 2, width: r.width, height: a.minY - b.maxY + 4)
                    lines.append((path, i, r, across, at))
                }
            }
        }
        lay(arrangement.cut(count: places), area, [])
        return (cells, lines)
    }

    private var dashes: [NSRect] {
        let n = plans.count + (plans.count < Self.most ? 1 : 0)
        let step: CGFloat = 26
        let y = canvas.minY - 44
        let x0 = bounds.midX - CGFloat(n - 1) * step / 2
        return (0 ..< n).map { NSRect(x: x0 + CGFloat($0) * step - 11, y: y - 8, width: 22, height: 16) }
    }

    // ── drawn ──

    private func ink(_ a: CGFloat) -> NSColor { NSColor(white: 1, alpha: a) }

    private func text(_ s: String, _ size: CGFloat, _ alpha: CGFloat, kern: CGFloat, at y: CGFloat) {
        let a = NSAttributedString(string: s, attributes: [.font: Popup.noto(size), .foregroundColor: ink(alpha), .kern: kern])
        let w = a.size().width
        a.draw(at: NSPoint(x: bounds.midX - w / 2, y: y))
    }

    override func draw(_ dirtyRect: NSRect) {
        let p = plan
        if naming == nil { text(p.name.uppercased(), 18, 0.85, kern: 7.2, at: bounds.maxY - 34) }
        let inUse = Tiler.shared.on && Tiler.shared.arrangement.rawValue == p.id
        let number = min(shown, plans.count - 1) + 1
        let about = "⌘\(number)  ·  " + (isOwn ? "\(places) " + (places == 1 ? "window" : "windows") : arrangement.stacks ? "one at a time" : "any number · shown with \(count)")
            + (inUse ? "  ·  in use" : "")
        text(about.uppercased(), 11, 0.5, kern: 2.2, at: bounds.maxY - 62)

        // the screen
        let c = canvas
        ink(0.16).setStroke()
        let frame = NSBezierPath(rect: c.insetBy(dx: 0.5, dy: 0.5))
        frame.lineWidth = 1
        frame.stroke()
        plus(at: [NSPoint(x: c.minX, y: c.minY), NSPoint(x: c.maxX, y: c.minY), NSPoint(x: c.minX, y: c.maxY), NSPoint(x: c.maxX, y: c.maxY)])

        let (cells, _) = layout()
        for (i, r) in cells.enumerated().reversed() {
            let on = selected == i
            if hover == i || on {
                ink(on ? 0.08 : 0.04).setFill()
                r.fill()
            }
            if arrangement.stacks {
                NSColor(white: 0, alpha: 0.25).setFill()
                r.fill()
            }
            ink(on ? 0.95 : 0.5).setStroke()
            let path = NSBezierPath(rect: r.insetBy(dx: 0.75, dy: 0.75))
            path.lineWidth = on ? 2 : 1.5
            path.stroke()
            let n = NSAttributedString(string: "\(i + 1)", attributes: [.font: Popup.noto(13), .foregroundColor: ink(on ? 0.9 : 0.45)])
            let s = n.size()
            if !arrangement.stacks || i == 0 {
                n.draw(at: NSPoint(x: r.midX - s.width / 2, y: r.midY - s.height / 2))
            }
        }

        // the layouts, a dash each (this one long), and a + for a new one
        let current = plans.firstIndex(where: { $0.id == Tiler.shared.arrangement.rawValue })
        for (i, r) in dashes.enumerated() {
            if i == plans.count {
                let a = NSAttributedString(string: "+", attributes: [.font: Popup.noto(15), .foregroundColor: ink(0.5)])
                let s = a.size()
                a.draw(at: NSPoint(x: r.midX - s.width / 2, y: r.midY - s.height / 2))
                continue
            }
            let w: CGFloat = i == shown ? 20 : 10
            ink(i == shown ? 0.6 : 0.25).setFill()
            NSBezierPath(roundedRect: NSRect(x: r.midX - w / 2, y: r.midY - 1, width: w, height: 2), xRadius: 1, yRadius: 1).fill()
            if i == current {
                ink(0.6).setFill()
                NSBezierPath(ovalIn: NSRect(x: r.midX - 1.5, y: r.midY - 9, width: 3, height: 3)).fill()
            }
        }

        let hints = [
            "←  →  layouts      ⌘⇧←  →  move it      ↑  ↓  windows shown      ↩  use it      N  new      R  rename      ⇧⌫  delete it",
            "click  a place      double click · V · H  cut it      drag  the lines      ⇧ arrows  bigger      ⌫  take it out",
        ]
        text(hints[0].uppercased(), 10, 0.5, kern: 1.6, at: 40)
        text(hints[1].uppercased(), 10, 0.5, kern: 1.6, at: 18)
    }

    private func plus(at points: [NSPoint]) {
        ink(0.5).setStroke()
        for p in points {
            let path = NSBezierPath()
            path.move(to: NSPoint(x: p.x - 6, y: p.y)); path.line(to: NSPoint(x: p.x + 6, y: p.y))
            path.move(to: NSPoint(x: p.x, y: p.y - 6)); path.line(to: NSPoint(x: p.x, y: p.y + 6))
            path.lineWidth = 1
            path.stroke()
        }
    }

    // ── changed ──

    /// one's own as it is shown (a builtin shown becomes one's own); nil for One at a Time
    private func ownTree() -> Tree? {
        if isOwn { return plan.tree ?? .leaf }
        if arrangement.stacks { NSSound.beep(); return nil }
        return Tree(arrangement.cut(count: count))
    }

    private func keep(_ tree: Tree) {
        var p = plan
        p.builtin = nil
        p.tree = tree
        Plans.update(p)
        needsDisplay = true
    }

    private func cut(_ i: Int, across: Bool) {
        guard let t = ownTree() else { return }
        keep(t.cutting(i, across: across))
        selected = i
    }

    private func takeOut(_ i: Int) {
        guard let t = ownTree(), let next = t.removing(i) else { return NSSound.beep() }
        keep(next)
        selected = min(i, next.leaves - 1)
    }

    private func grow(_ i: Int, across: Bool, after: Bool) {
        guard let t = ownTree(), let next = t.growing(i, across: across, after: after) else { return NSSound.beep() }
        keep(next)
    }

    private func newPlan() {
        let list = plans
        guard list.count < Self.most else { return NSSound.beep() }
        var n = list.count + 1
        while list.contains(where: { $0.name == "Layout \(n)" }) { n += 1 }
        let p = Plan(id: "own-\(Int(Date().timeIntervalSince1970 * 1000))", name: "Layout \(n)", builtin: nil,
                     tree: .split(across: true, parts: [.leaf, .leaf], shares: [1, 1]))
        Plans.all = list + [p]
        shown = Plans.all.count - 1
        selected = 0
        needsDisplay = true
    }

    private func deletePlan() {
        var list = plans
        guard list.count > 1 else { return NSSound.beep() }
        list.remove(at: min(shown, list.count - 1))
        Plans.all = list
        shown = min(shown, list.count - 1)
        selected = nil
        needsDisplay = true
    }

    /// ⌘⇧← / ⌘⇧→: the layout shown traded with the one before or after it (its number, ⌘1…⌘9, with it)
    private func move(_ way: Int) {
        endNaming(keep: true)
        var list = plans
        guard pending == nil, list.indices.contains(shown), list.indices.contains(shown + way) else { return NSSound.beep() }
        list.swapAt(shown, shown + way)
        Plans.all = list
        shown += way
        needsDisplay = true
    }

    private func go(_ way: Int) {
        endNaming(keep: true)
        let n = plans.count
        shown = (shown + way + n) % n
        selected = nil
        needsDisplay = true
    }

    // ── its name ──

    /// the name typed anew where it stands: ↩ keeps it, Esc leaves it
    private func rename() {
        guard naming == nil else { return }
        let f = NSTextField(string: plan.name)
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.alignment = .center
        f.font = Popup.noto(18)
        f.textColor = ink(0.9)
        f.delegate = self
        f.frame = NSRect(x: 60, y: bounds.maxY - 40, width: bounds.width - 120, height: 28)
        addSubview(f)
        naming = f
        needsDisplay = true
        window?.makeFirstResponder(f)
        f.currentEditor()?.selectAll(nil)
    }

    private func endNaming(keep: Bool) {
        guard let f = naming else { return }
        naming = nil
        let name = f.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        f.removeFromSuperview()
        if keep, !name.isEmpty {
            var p = plan
            p.name = String(name.prefix(28))
            Plans.update(p)
        }
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): endNaming(keep: true); return true
        case #selector(NSResponder.cancelOperation(_:)): endNaming(keep: false); return true
        default: return false
        }
    }

    func controlTextDidEndEditing(_ obj: Notification) { endNaming(keep: true) }

    // ── the mouse ──

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect, .cursorUpdate], owner: self))
    }

    private func cellAt(_ p: NSPoint) -> Int? {
        let cells = layout().cells
        return arrangement.stacks ? (cells.contains { $0.contains(p) } ? 0 : nil) : cells.firstIndex { $0.contains(p) }
    }

    private func lineAt(_ p: NSPoint) -> (path: [Int], line: Int, room: NSRect, across: Bool, at: NSRect)? {
        guard isOwn else { return nil }
        return layout().lines.first { $0.at.insetBy(dx: -4, dy: -4).contains(p) }
    }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        let h = cellAt(p)
        if h != hover { hover = h; needsDisplay = true }
        if let l = lineAt(p) { (l.across ? NSCursor.resizeLeftRight : NSCursor.resizeUpDown).set() } else { NSCursor.arrow.set() }
    }

    override func mouseExited(with event: NSEvent) { hover = nil; needsDisplay = true; NSCursor.arrow.set() }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let p = convert(event.locationInWindow, from: nil)
        if event.clickCount == 2 && p.y > bounds.maxY - 48 { return rename() }
        if let i = dashes.firstIndex(where: { $0.insetBy(dx: -2, dy: -6).contains(p) }) {
            if i == plans.count { newPlan() } else { shown = i; selected = nil; needsDisplay = true }
            return
        }
        if let l = lineAt(p), case .split(_, _, let shares)? = plan.tree.map({ $0.at(l.path) }) {
            drag = (l.path, l.line, l.room, l.across, shares)
            return
        }
        guard let i = cellAt(p) else { selected = nil; needsDisplay = true; return }
        selected = i
        needsDisplay = true
        if event.clickCount == 2 {
            let r = layout().cells[i]
            let wide = r.width >= r.height
            cut(i, across: event.modifierFlags.contains(.option) ? !wide : wide)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let d = drag, var tree = plan.tree else { return }
        let p = convert(event.locationInWindow, from: nil)
        var shares = d.shares
        let total = shares.reduce(0, +)
        let frac = d.across ? (p.x - d.room.minX) / max(d.room.width, 1) : (d.room.maxY - p.y) / max(d.room.height, 1)
        let before = shares[0 ..< d.line].reduce(0, +)
        let both = shares[d.line] + shares[d.line + 1]
        let least = total * 0.06
        let mine = min(max(Double(frac) * total - before, least), both - least)
        shares[d.line] = mine
        shares[d.line + 1] = both - mine
        tree = tree.sharing(d.path, shares)
        // drawn as it moves; kept (and the windows tiled again) when let go
        var p2 = plan
        p2.tree = tree
        pending = p2
        needsDisplay = true
    }

    /// the layout as a line is dragged, before it is kept
    private var pending: Plan?

    override func mouseUp(with event: NSEvent) {
        drag = nil
        if let p = pending { pending = nil; Plans.update(p) }
        needsDisplay = true
    }

    // ── the keys ──

    override func keyDown(with event: NSEvent) {
        let mods = event.modifierFlags.intersection([.command, .shift, .control, .option])
        let n = places
        switch (Int(event.keyCode), mods) {
        case (kVK_Escape, _): window?.close()
        case (kVK_LeftArrow, []): go(-1)
        case (kVK_RightArrow, []): go(1)
        case (kVK_LeftArrow, [.command, .shift]): move(-1)
        case (kVK_RightArrow, [.command, .shift]): move(1)
        case (kVK_UpArrow, []):
            guard !isOwn, !arrangement.stacks, count < 9 else { return NSSound.beep() }
            count += 1; needsDisplay = true
        case (kVK_DownArrow, []):
            guard !isOwn, !arrangement.stacks, count > 1 else { return NSSound.beep() }
            count -= 1; needsDisplay = true
        case (kVK_Tab, []): selected = ((selected ?? -1) + 1) % n; needsDisplay = true
        case (kVK_Tab, .shift): selected = ((selected ?? n) - 1 + n) % n; needsDisplay = true
        case (kVK_ANSI_V, []): cut(selected ?? 0, across: true)
        case (kVK_ANSI_H, []): cut(selected ?? 0, across: false)
        case (kVK_Delete, []), (kVK_ForwardDelete, []):
            guard let i = selected else { return NSSound.beep() }
            takeOut(i)
        case (kVK_Delete, .shift): deletePlan()
        case (kVK_ANSI_N, []): newPlan()
        case (kVK_ANSI_R, []): rename()
        case (kVK_LeftArrow, .shift): if let i = selected { grow(i, across: true, after: false) }
        case (kVK_RightArrow, .shift): if let i = selected { grow(i, across: true, after: true) }
        case (kVK_UpArrow, .shift): if let i = selected { grow(i, across: false, after: false) }
        case (kVK_DownArrow, .shift): if let i = selected { grow(i, across: false, after: true) }
        case (kVK_Return, []), (kVK_ANSI_KeypadEnter, []):
            Tiler.shared.choose(arrangement)
            window?.close()
        default: super.keyDown(with: event)
        }
    }
}
