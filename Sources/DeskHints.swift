import AppKit
import AVFoundation

/// ⌘I with nothing but the desk in front: the hints for the desk. The windows over it go, softly (the wallpaper,
/// as it is on the screen, fades in over them), its own pieces stay over that, and from each one a line is
/// drawn to a card saying what it is (HintBoard). Only while the keys are held: let go, they go. A video
/// wallpaper goes on moving under them. A Re app in front shows its own (its window, the same way).
enum DeskHints {
    private(set) static var shown = false
    private static var cover: NSWindow?
    private static var boardWindow: NSWindow?
    private static var board: HintBoard?
    private static var raised: [NSWindow] = []
    private static var watchers: [NSObjectProtocol] = []
    /// how many times they have been shown: a hide still fading is not undone by a show after it
    private static var round = 0

    /// over every window, under the popups
    private static let level = NSWindow.Level.floating
    /// where the desk's pieces stand as they are: just above the desktop icons
    private static let deskLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)

    /// ⌘I pressed: shown while held
    static func pressed() {
        if !shown { show() }
    }

    /// ⌘ or I let go: gone
    static func released() { hide() }

    /// what a corner's word is
    static func corner(_ c: Corner) -> Hint {
        let what: String
        switch c.name {
        case "FILE": what = "your files, music, books and pictures"
        case "SURF": what = "the web, quietly"
        case "TERM": what = "the shell, and an LLM to talk to"
        default: what = "notes, in four spaces: feel, body, mind, soul"
        }
        let keys: [String: DeskKey] = ["FILE": .openFile, "SURF": .openSurf, "TERM": .openTerm, "NOTE": .openNote]
        let key = keys[c.name].map { " (\($0.shortcut.text))" } ?? ""
        let slot = CornerSwap.slot(of: c) + 1
        return Hint(name: c.word, words: "\(c.app): \(what). A click opens it\(key). ⌃\(slot) and an arrow move it to another corner.")
    }

    static func show() {
        guard !shown, let screen = NSScreen.screens.first, let desk = NSApp.delegate as? Desk else { return }
        shown = true
        round += 1
        let pieces = desk.hintPieces

        // the wallpaper over the windows, as it is on the screen
        let coverWindow = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        coverWindow.isOpaque = false
        coverWindow.backgroundColor = .clear
        coverWindow.hasShadow = false
        coverWindow.ignoresMouseEvents = true
        coverWindow.level = level
        coverWindow.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        let view = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
        let layer = CALayer()
        layer.frame = view.bounds
        if let player = LiveWallpaper.shared.player, let url = LiveWallpaper.shared.url {
            // a video: the same one, playing on as it is under the windows
            layer.masksToBounds = true
            let art = CALayer()
            let over = WallpaperBlur.on ? WallpaperBlur.radius * 2 : 0
            art.frame = layer.bounds.insetBy(dx: -over, dy: -over)
            if let still = Crossfade.picture(Wallpapers.still(of: url), for: screen) {
                art.contents = still
                art.contentsGravity = .resizeAspectFill
                art.masksToBounds = true
            }
            let video = AVPlayerLayer(player: player)
            video.videoGravity = .resizeAspectFill
            video.frame = art.bounds
            art.addSublayer(video)
            if WallpaperBlur.on { art.filters = WallpaperBlur.filters() }
            layer.addSublayer(art)
            view.layerUsesCoreImageFilters = true
        } else if let url = NSWorkspace.shared.desktopImageURL(for: screen), let sharp = Crossfade.picture(url, for: screen) {
            layer.contents = LiveWallpaper.shared.url == nil && WallpaperBlur.on ? WallpaperBlur.blurred(sharp, for: screen) ?? sharp : sharp
            layer.contentsGravity = .resizeAspectFill
            layer.masksToBounds = true
        } else {
            layer.backgroundColor = NSColor.black.cgColor
        }
        // a little darker, for the sign in the middle to stand out white
        let dusk = CALayer()
        dusk.frame = layer.bounds
        dusk.backgroundColor = NSColor(white: 0, alpha: 0.28).cgColor
        layer.addSublayer(dusk)
        view.layer = layer
        view.wantsLayer = true
        coverWindow.contentView = view
        coverWindow.setFrame(screen.frame, display: true)
        coverWindow.alphaValue = 0
        coverWindow.orderFrontRegardless()
        cover = coverWindow
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            coverWindow.animator().alphaValue = 1
        }

        // the desk's pieces over it
        raised = pieces
        for w in pieces {
            w.level = NSWindow.Level(rawValue: level.rawValue + 1)
            w.orderFrontRegardless()
        }

        // the frames, lines and cards over all
        let targets: [HintBoard.Target] = pieces.compactMap { w in
            guard let hint = w.hint?() else { return nil }
            let inside = w.hintRect?() ?? w.contentView?.bounds ?? .zero
            guard inside.width > 0, inside.height > 0 else { return nil }
            let r = inside.offsetBy(dx: w.frame.minX - screen.frame.minX, dy: w.frame.minY - screen.frame.minY)
            return HintBoard.Target(rect: r, hint: hint)
        }
        HintBoard.shade = 0
        let top = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        top.isOpaque = false
        top.backgroundColor = .clear
        top.hasShadow = false
        top.level = NSWindow.Level(rawValue: level.rawValue + 2)
        top.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        let b = HintBoard(frame: NSRect(origin: .zero, size: screen.frame.size), targets: targets,
                          nameFont: Popup.noto(11), wordsFont: Popup.kurale(13))
        b.onClick = { hide() }
        b.sign = Bundle.main.image(forResource: "sign")
        top.contentView = b
        top.setFrame(screen.frame, display: true)
        top.orderFrontRegardless()
        boardWindow = top
        board = b
        b.show()

        // another app in front, another desktop: gone
        let ws = NSWorkspace.shared.notificationCenter
        watchers.append(ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if app?.bundleIdentifier != "com.apple.finder" && app != NSRunningApplication.current { hide() }
        })
        watchers.append(ws.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { _ in hide() })
    }

    static func hide() {
        guard shown else { return }
        shown = false
        let mine = round
        watchers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        watchers = []
        let top = boardWindow, coverWindow = cover, back = raised
        boardWindow = nil
        cover = nil
        raised = []
        board?.hide { top?.orderOut(nil) }
        board = nil
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            coverWindow?.animator().alphaValue = 0
        }, completionHandler: {
            coverWindow?.orderOut(nil)
            // the pieces back under the windows, once these are there again (unless shown again meanwhile)
            guard mine == round, !shown else { return }
            for w in back { w.level = deskLevel }
        })
    }
}
