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
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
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

    func setDetached(_ on: Bool) {
        guard on != isDetached else { return }
        if styleMask.contains(.fullScreen) { toggleFullScreen(nil) }
        saveFrame(usingName: frameAutosaveName)
        isDetached = on
        isExcludedFromWindowsMenu = !on
        level = on ? .normal : .floating
        if !on && isMiniaturized { deminiaturize(nil) }
        collectionBehavior = on ? [.fullScreenPrimary, .managed] : [.canJoinAllSpaces, .fullScreenAuxiliary]
        minSize = on ? NSSize(width: 480, height: 320) : NSSize(width: 240, height: 150)
        let name = on ? "MeetWindow" : "MiniMeet"
        setFrameAutosaveName(name)
        if !setFrameUsingName(name), on, let screen = (screen ?? NSScreen.main)?.visibleFrame {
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
        if event.clickCount == 2 {
            window?.zoom(nil)
        } else {
            window?.performDrag(with: event)
        }
    }
}
