import AppKit
import WebKit

final class MiniMeetPanel: NSWindow {
    private let host = NSView()
    private var micButton: NSButton!
    private var cameraButton: NSButton!
    var onExpand: (() -> Void)?
    var onMic: (() -> Void)?
    var onCamera: (() -> Void)?
    var onLeave: (() -> Void)?
    private static let toolbarMinHeight: CGFloat = 360
    private var cropTop: NSLayoutConstraint!
    private var cropBottom: NSLayoutConstraint!
    private var detachButton: NSButton!
    private(set) var isDetached = false
    private var miniFrame: NSRect?
    private static let detachSize = NSSize(width: 640, height: 420)

    init() {
        let size = NSSize(width: 360, height: 220)
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(x: screen.maxX - size.width - 24, y: screen.minY + 24)
        super.init(contentRect: NSRect(origin: origin, size: size),
                   styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        title = L.meet
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        level = .floating
        isExcludedFromWindowsMenu = true
        isMovableByWindowBackground = true
        collectionBehavior = [.managed, .fullScreenAuxiliary]
        minSize = NSSize(width: 240, height: 150)
        isReleasedWhenClosed = false
        setFrameAutosaveName("MiniMeet")

        let root = NSView()
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor.black.cgColor
        contentView = root
        host.translatesAutoresizingMaskIntoConstraints = false
        host.clipsToBounds = true
        root.addSubview(host)

        micButton = Glass.iconButton("mic.fill", tooltip: L.toggleMic + "  ⌥⌘M", target: self, action: #selector(micClicked))
        cameraButton = Glass.iconButton("video.fill", tooltip: L.toggleCamera + "  ⌥⌘V", target: self, action: #selector(cameraClicked))
        let expand = Glass.iconButton("arrow.up.left.and.arrow.down.right", tooltip: L.openGDesk, target: self, action: #selector(expandClicked))
        let leave = Glass.iconButton("phone.down.fill", tooltip: L.leaveCall, target: self, action: #selector(leaveClicked))
        leave.contentTintColor = .systemRed
        detachButton = Glass.iconButton("macwindow", tooltip: L.separateWindow + "  ⌥⌘D", target: self, action: #selector(detachClicked))
        let controls = NSStackView(views: [micButton, cameraButton, leave, detachButton, expand])
        controls.spacing = 0
        controls.translatesAutoresizingMaskIntoConstraints = false
        let handle = DragStrip()
        handle.translatesAutoresizingMaskIntoConstraints = false
        handle.addSubview(controls)
        root.addSubview(handle)

        NSLayoutConstraint.activate([
            handle.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            handle.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            handle.topAnchor.constraint(equalTo: root.topAnchor),
            handle.heightAnchor.constraint(equalToConstant: 30),
            controls.trailingAnchor.constraint(equalTo: handle.trailingAnchor, constant: -6),
            controls.centerYAnchor.constraint(equalTo: handle.centerYAnchor),
            host.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            host.topAnchor.constraint(equalTo: handle.bottomAnchor),
            host.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        update(micMuted: nil, cameraOff: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(liveResizeStarted),
                                               name: NSWindow.willStartLiveResizeNotification, object: self)
        NotificationCenter.default.addObserver(self, selector: #selector(liveResizeEnded),
                                               name: NSWindow.didEndLiveResizeNotification, object: self)
    }

    @objc private func liveResizeStarted() {
        if !isDetached { miniFrame = frame }
    }

    @objc private func liveResizeEnded() {
        guard !isDetached, frame.width > Self.detachSize.width || frame.height > Self.detachSize.height else { return }
        setDetached(true, keepFrame: true)
    }

    private var shownState: (mic: Bool, cam: Bool)?

    func update(micMuted: Bool?, cameraOff: Bool?) {
        let mic = micMuted ?? false
        let cam = cameraOff ?? false
        if let shownState, shownState == (mic, cam) { return }
        shownState = (mic, cam)
        micButton.image = NSImage(systemSymbolName: mic ? "mic.slash.fill" : "mic.fill", accessibilityDescription: L.toggleMic)?
            .withSymbolConfiguration(.init(pointSize: 14, weight: .semibold))
        micButton.contentTintColor = mic ? .systemRed : .labelColor
        cameraButton.image = NSImage(systemSymbolName: cam ? "video.slash.fill" : "video.fill", accessibilityDescription: L.toggleCamera)?
            .withSymbolConfiguration(.init(pointSize: 14, weight: .semibold))
        cameraButton.contentTintColor = cam ? .systemRed : .labelColor
        miniwindowImage = Self.dockImage(micMuted: mic, cameraOff: cam)
    }

    private static func dockImage(micMuted: Bool, cameraOff: Bool) -> NSImage {
        NSImage(size: NSSize(width: 256, height: 256), flipped: false) { rect in
            let card = rect.insetBy(dx: 16, dy: 16)
            let path = NSBezierPath(roundedRect: card, xRadius: 52, yRadius: 52)
            NSGradient(colors: [NSColor(srgbRed: 0.13, green: 0.16, blue: 0.24, alpha: 1),
                                NSColor(srgbRed: 0.05, green: 0.06, blue: 0.1, alpha: 1)])!.draw(in: path, angle: -90)
            let badges: [(String, Bool)] = [(micMuted ? "mic.slash.fill" : "mic.fill", micMuted),
                                            (cameraOff ? "video.slash.fill" : "video.fill", cameraOff)]
            let d: CGFloat = 92, gap: CGFloat = 20
            var x = card.midX - d - gap / 2
            for (name, off) in badges {
                let circle = NSRect(x: x, y: card.midY - d / 2 + 16, width: d, height: d)
                (off ? NSColor.systemRed : NSColor.white.withAlphaComponent(0.18)).setFill()
                NSBezierPath(ovalIn: circle).fill()
                let config = NSImage.SymbolConfiguration(pointSize: 40, weight: .semibold).applying(.init(paletteColors: [.white]))
                if let glyph = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) {
                    let s = glyph.size
                    glyph.draw(in: NSRect(x: circle.midX - s.width / 2, y: circle.midY - s.height / 2, width: s.width, height: s.height))
                }
                x += d + gap
            }
            let pill = NSRect(x: card.midX - 70, y: card.minY + 24, width: 140, height: 40)
            NSColor.systemRed.setFill()
            NSBezierPath(roundedRect: pill, xRadius: 20, yRadius: 20).fill()
            let config = NSImage.SymbolConfiguration(pointSize: 22, weight: .bold).applying(.init(paletteColors: [.white]))
            if let glyph = NSImage(systemSymbolName: "phone.down.fill", accessibilityDescription: nil)?.withSymbolConfiguration(config) {
                let s = glyph.size
                glyph.draw(in: NSRect(x: pill.midX - s.width / 2, y: pill.midY - s.height / 2, width: s.width, height: s.height))
            }
            return true
        }
    }

    @objc private func micClicked() { onMic?() }
    @objc private func leaveClicked() { onLeave?() }

    func crop(top: CGFloat, bottom: CGFloat) {
        let top = isDetached ? 0 : top
        let bottom = isDetached || host.bounds.height >= Self.toolbarMinHeight ? 0 : bottom
        guard abs(cropTop.constant + top) > 1 || abs(cropBottom.constant - bottom) > 1 else { return }
        cropTop.constant = -top
        cropBottom.constant = bottom
    }
    @objc private func cameraClicked() { onCamera?() }

    func adopt(_ webView: WKWebView) {
        webView.removeFromSuperview()
        host.addSubview(webView)
        webView.isHidden = false
        cropTop = webView.topAnchor.constraint(equalTo: host.topAnchor)
        cropBottom = webView.bottomAnchor.constraint(equalTo: host.bottomAnchor)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            cropTop, cropBottom,
        ])
        if !isDetached, frame.width > Self.detachSize.width || frame.height > Self.detachSize.height {
            setFrame(NSRect(x: frame.maxX - 360, y: frame.minY, width: 360, height: 220), display: false)
        }
        orderFrontRegardless()
    }

    override func close() {
        if isDetached { setDetached(false); return }
        orderOut(nil)
        onExpand?()
    }

    override func orderOut(_ sender: Any?) {
        super.orderOut(sender)
        setDetached(false)
    }

    @objc private func detachClicked() { setDetached(!isDetached) }

    func setDetached(_ on: Bool, keepFrame: Bool = false) {
        guard on != isDetached else { return }
        if styleMask.contains(.fullScreen) { toggleFullScreen(nil) }
        if !keepFrame { saveFrame(usingName: frameAutosaveName) }
        isDetached = on
        isExcludedFromWindowsMenu = !on
        level = on ? .normal : .floating
        if !on && isMiniaturized { deminiaturize(nil) }
        collectionBehavior = on ? [.fullScreenPrimary, .managed] : [.managed, .fullScreenAuxiliary]
        minSize = on ? NSSize(width: 480, height: 320) : NSSize(width: 240, height: 150)
        let name = on ? "MeetWindow" : "MiniMeet"
        setFrameAutosaveName(name)
        if keepFrame {
            saveFrame(usingName: name)
        } else if !on, let miniFrame {
            setFrame(miniFrame, display: true)
        } else if !setFrameUsingName(name), on, let screen = (screen ?? NSScreen.main)?.visibleFrame {
            setFrame(NSRect(x: screen.midX - 480, y: screen.midY - 300, width: 960, height: 600), display: true)
        }
        detachButton.image = NSImage(systemSymbolName: on ? "pip.enter" : "macwindow", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 14, weight: .semibold))
        detachButton.toolTip = (on ? L.miniWindow : L.separateWindow) + "  ⌥⌘D"
        if on { NSApp.activate(); makeKeyAndOrderFront(nil) }
    }

    @objc private func expandClicked() {
        onExpand?()
    }
}

private final class DragStrip: NSView {
    override var mouseDownCanMoveWindow: Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2, let panel = window as? MiniMeetPanel, !panel.isDetached {
            panel.setDetached(true)
        } else if event.clickCount == 2 {
            window?.zoom(nil)
        } else {
            window?.performDrag(with: event)
        }
    }
}
