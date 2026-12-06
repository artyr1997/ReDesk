import AppKit
import ApplicationServices

/// Monolith (⌃⌥-): two windows of the same app standing side by side (or one over the other) become one: the
/// room between them closed, one glass under both, their side buttons gone, and what they show tied together
/// (each app says how: a list beside what it lists, the one shown as the one chosen). Windows of different apps
/// never join. Two at most for now: of each app's windows on a screen, the first two found touching (in the
/// turn's order, newest first). Each app is told which of its windows is joined to which (WindowJoins).
enum Monolith {
    /// on, and the windows tiled side by side (stacked, each one is alone)
    static var on: Bool { Tiler.shared.on && Tiler.shared.monolith && !Tiler.shared.arrangement.stacks }

    enum Way { case across, down }

    struct Pair {
        /// the one on the left (or on top), and the other
        let lead: Int
        let trail: Int
        let way: Way
    }

    private static func pid(_ e: AXUIElement) -> pid_t? {
        var p: pid_t = 0
        return AXUIElementGetPid(e, &p) == .success ? p : nil
    }

    /// whether `a` and `b` stand edge to edge, the room between them no more than the tiles' gap and the edge
    /// shared nearly whole: the way, and whether `a` comes first (left of `b`, or over it)
    static func touching(_ a: NSRect, _ b: NSRect) -> (Way, Bool)? {
        let room = edgeGap + 2
        func overlap(_ a0: CGFloat, _ a1: CGFloat, _ b0: CGFloat, _ b1: CGFloat) -> CGFloat { min(a1, b1) - max(a0, b0) }
        if overlap(a.minY, a.maxY, b.minY, b.maxY) >= 0.9 * min(a.height, b.height) {
            let d = b.minX - a.maxX, e = a.minX - b.maxX
            if d > -2 && d <= room { return (.across, true) }
            if e > -2 && e <= room { return (.across, false) }
        }
        if overlap(a.minX, a.maxX, b.minX, b.maxX) >= 0.9 * min(a.width, b.width) {
            // (the screen's way up: the one over the other has the greater y)
            let d = a.minY - b.maxY, e = b.minY - a.maxY
            if d > -2 && d <= room { return (.down, true) }
            if e > -2 && e <= room { return (.down, false) }
        }
        return nil
    }

    /// the windows joined, by their places in `rects`
    static func pairs(_ elements: [AXUIElement], _ rects: [NSRect]) -> [Pair] {
        guard on, elements.count == rects.count else { return [] }
        let pids = elements.map(pid)
        var result: [Pair] = []
        var apps = Set<pid_t>()
        for i in rects.indices {
            guard let p = pids[i], !apps.contains(p) else { continue }
            for j in rects.indices where j > i && pids[j] == p {
                guard let (way, first) = touching(rects[i], rects[j]) else { continue }
                result.append(Pair(lead: first ? i : j, trail: first ? j : i, way: way))
                apps.insert(p)
                break
            }
        }
        return result
    }

    /// the places with the room between each pair closed: each of the two grown halfway into it
    static func close(_ rects: [NSRect], _ elements: [AXUIElement]) -> [NSRect] {
        var r = rects
        for p in pairs(elements, rects) {
            let a = r[p.lead], b = r[p.trail]
            switch p.way {
            case .across:
                let mid = ((a.maxX + b.minX) / 2).rounded()
                r[p.lead] = NSRect(x: a.minX, y: a.minY, width: mid - a.minX, height: a.height)
                r[p.trail] = NSRect(x: mid, y: b.minY, width: b.maxX - mid, height: b.height)
            case .down:
                let mid = ((b.maxY + a.minY) / 2).rounded()
                r[p.lead] = NSRect(x: a.minX, y: mid, width: a.width, height: a.maxY - mid)
                r[p.trail] = NSRect(x: b.minX, y: b.minY, width: b.width, height: mid - b.minY)
            }
        }
        return r
    }

    /// each pair's whole: where its one glass goes
    static func wholes(_ elements: [AXUIElement], _ rects: [NSRect]) -> [NSRect] {
        pairs(elements, rects).map { rects[$0.lead].union(rects[$0.trail]) }
    }

    // ── one glass under each pair ──

    private static var glass: [GlassBackdrop] = []

    /// a glass under each of these, gliding there; the others put away
    static func lay(_ wholes: [NSRect], duration: Double = 0.32) {
        while glass.count < wholes.count { glass.append(GlassBackdrop()) }
        for (i, g) in glass.enumerated() {
            if i < wholes.count { g.show(wholes[i], duration: duration) } else { g.hide() }
        }
    }

    static func clear() { lay([]) }
}
