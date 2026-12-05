import AppKit

/// The corner words as one likes them: a right click on one and the word typed anew, exactly four characters,
/// in any language or script (Enter keeps it, Esc leaves it; Enter with nothing typed gives it its own again).
/// Kept. The Re apps' side buttons the same way, each in its own app.
enum DeskWords {
    static let changed = Notification.Name("ReDeskWordsChanged")
    /// a word being typed: the corner word's window takes the keys meanwhile
    static var renaming = false

    private static var kept: [String: String] { UserDefaults.standard.dictionary(forKey: "words") as? [String: String] ?? [:] }

    static func own(_ name: String) -> String? { kept[name] }

    static func set(_ name: String, _ value: String?) {
        var d = kept
        d[name] = value
        UserDefaults.standard.set(d, forKey: "words")
        NotificationCenter.default.post(name: changed, object: nil)
    }

    /// ⌃, a corner's number and Enter: the button standing in that corner (0 top left … 3 bottom right)
    /// renamed, in the Re app in front, else the desk's word there
    static func renameAt(_ corner: Int) {
        if let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, tiledApps.contains(front) {
            DistributedNotificationCenter.default().postNotificationName(
                Notification.Name("com.artursavytskyi.re.arrange"), object: "\(front) rename\(corner + 1) here", userInfo: nil, deliverImmediately: true)
            return
        }
        guard let main = NSScreen.screens.first else { return }
        let view = NSApp.windows.compactMap { $0.contentView as? WordView }.first { v in
            CornerSwap.slot(of: v.corner) == corner && v.window.map { main.frame.intersects($0.frame) } == true
        }
        if let view { rename(view) }
    }

    static func rename(_ view: WordView) {
        guard let window = view.window, view.editing == nil else { return }
        renaming = true
        let field = RenameField()
        field.frame = NSRect(x: 0, y: 0, width: 1, height: 1)
        view.addSubview(field)
        view.editing = ""
        field.onChange = { view.editing = $0 }
        field.onEnd = { text in
            renaming = false
            field.removeFromSuperview()
            view.editing = nil
            if let text { set(view.corner.name, text.isEmpty ? nil : text) }
            window.resignKey()
        }
        field.owner = view
        NSApp.activate(ignoringOtherApps: true)
        window.makeKey()
        field.start(in: window)
    }
}

/// An unseen field that takes what is typed for a word of four (the keyboard's input methods with it, so any
/// script): it tells each change, in capitals. The fourth character keeps the word at once; Enter with nothing typed
/// gives the word its own again; Esc, a click anywhere (a right click on the same button too), another app or window in
/// front: it ends unchanged (nil), the word back as it was.
final class RenameField: NSTextField, NSTextFieldDelegate {
    var onChange: ((String) -> Void)?
    var onEnd: ((String?) -> Void)?
    /// the button or word being renamed: a click on it ends it, and does nothing else
    weak var owner: NSView?
    private var done = false
    private var monitors: [Any] = []
    private var watchers: [NSObjectProtocol] = []
    static let length = 4

    init() {
        super.init(frame: .zero)
        delegate = self
        isBordered = false
        drawsBackground = false
        focusRingType = .none
        alphaValue = 0.01
        textColor = .clear
    }

    required init?(coder: NSCoder) { fatalError() }

    /// typing begins: the keys and the clicks watched until it ends
    func start(in window: NSWindow) {
        if let m = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] e in
            guard let self, !self.done else { return e }
            // a word being composed (an input method): its own Enter and Esc
            if (self.currentEditor() as? NSTextView)?.hasMarkedText() == true { return e }
            switch e.keyCode {
            case 53: self.end(nil); return nil
            case 36, 76: self.keep(); return nil
            default: return e
            }
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown], handler: { [weak self] e in
            guard let self, !self.done else { return e }
            let onOwner = self.owner.map { o in o.window === e.window && o.bounds.contains(o.convert(e.locationInWindow, from: nil)) } ?? false
            self.end(nil)
            return onOwner ? nil : e
        }) { monitors.append(m) }
        let center = NotificationCenter.default
        watchers.append(center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in self?.end(nil) })
        watchers.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [weak self] _ in self?.end(nil) })
        if !window.makeFirstResponder(self) { end(nil) }
    }

    private func keep() {
        let text = stringValue
        if text.isEmpty || text.count == Self.length { end(text) } else { NSSound.beep() }
    }

    private func end(_ text: String?) {
        guard !done else { return }
        done = true
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        watchers.forEach(NotificationCenter.default.removeObserver)
        watchers = []
        onEnd?(text)
    }

    /// in capitals as it is typed (a script without them as it is); the fourth one typed keeps it at once
    func controlTextDidChange(_ obj: Notification) {
        let composing = (currentEditor() as? NSTextView)?.hasMarkedText() == true
        var text = stringValue.replacingOccurrences(of: "\n", with: "")
        if text.count > Self.length { text = String(text.prefix(Self.length)) }
        if !composing {
            text = text.uppercased()
            if text != stringValue { stringValue = text }
        }
        onChange?(text)
        if !composing && text.count == Self.length { end(text) }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): keep(); return true
        case #selector(NSResponder.cancelOperation(_:)): end(nil); return true
        default: return false
        }
    }

    func controlTextDidEndEditing(_ obj: Notification) { end(nil) }
}
