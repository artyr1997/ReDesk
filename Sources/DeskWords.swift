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
        NSApp.activate(ignoringOtherApps: true)
        window.makeKey()
        window.makeFirstResponder(field)
    }
}

/// An unseen field that takes what is typed for a word of four (the keyboard's input methods with it, so any
/// script): it tells each change; Enter ends it with exactly four (else nothing happens), or with nothing (its
/// own word again); Esc, or the focus gone, ends it unchanged (nil).
final class RenameField: NSTextField, NSTextFieldDelegate {
    var onChange: ((String) -> Void)?
    var onEnd: ((String?) -> Void)?
    private var done = false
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

    private func end(_ text: String?) {
        guard !done else { return }
        done = true
        onEnd?(text)
    }

    func controlTextDidChange(_ obj: Notification) {
        var text = stringValue.replacingOccurrences(of: "\n", with: "")
        if text.count > Self.length { text = String(text.prefix(Self.length)); stringValue = text }
        onChange?(text)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline(_:)):
            let text = stringValue
            if text.isEmpty || text.count == Self.length { end(text) } else { NSSound.beep() }
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            end(nil)
            return true
        default:
            return false
        }
    }

    func controlTextDidEndEditing(_ obj: Notification) { end(nil) }
}
