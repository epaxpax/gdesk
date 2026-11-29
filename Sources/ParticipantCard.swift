import AppKit

final class ParticipantCard: NSPanel {
    var onEmail: ((String) -> Void)?
    var onSchedule: ((String) -> Void)?
    var onChat: ((String) -> Void)?

    private let avatar = NSImageView()
    private let name = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    private var actionButtons: [NSButton] = []
    private var avatarURL: URL?
    private(set) var participantID: String?
    private(set) var email: String?
    private var overTile = false
    private var overCard = false
    private var tileFrame = NSRect.zero
    private var hideWork: DispatchWorkItem?
    private static let width: CGFloat = 300

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 110),
                   styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        collectionBehavior = [.fullScreenAuxiliary, .transient]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true

        avatar.wantsLayer = true
        avatar.layer?.cornerRadius = 22
        avatar.layer?.masksToBounds = true
        avatar.imageScaling = .scaleProportionallyUpOrDown
        name.font = .systemFont(ofSize: 14, weight: .semibold)
        name.lineBreakMode = .byTruncatingTail
        detail.font = .systemFont(ofSize: 12)
        detail.textColor = .secondaryLabelColor
        detail.lineBreakMode = .byTruncatingMiddle
        for label in [name, detail] { label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal) }

        let email = Glass.iconButton("envelope", tooltip: L.sendEmail, target: self, action: #selector(emailClicked))
        let schedule = Glass.iconButton("calendar.badge.plus", tooltip: L.scheduleMeeting, target: self, action: #selector(scheduleClicked))
        let chat = Glass.iconButton("bubble.left", tooltip: L.chatWith, target: self, action: #selector(chatClicked))
        let copy = Glass.iconButton("doc.on.doc", tooltip: L.copyEmail, target: self, action: #selector(copyClicked))
        actionButtons = [email, schedule, chat, copy]
        let buttons = NSStackView(views: actionButtons)
        buttons.spacing = 4

        let text = NSStackView(views: [name, detail])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 2
        let header = NSStackView(views: [avatar, text])
        header.spacing = 12
        header.alignment = .centerY
        let stack = NSStackView(views: [header, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 16, bottom: 12, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            avatar.widthAnchor.constraint(equalToConstant: 44),
            avatar.heightAnchor.constraint(equalToConstant: 44),
            stack.widthAnchor.constraint(equalToConstant: Self.width),
            header.trailingAnchor.constraint(lessThanOrEqualTo: stack.trailingAnchor, constant: -16),
        ])

        let glass = Glass.wrap(stack, cornerRadius: 18)
        let root = NSView()
        root.addSubview(glass)
        glass.pinEdges(to: root)
        root.addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                            owner: self, userInfo: nil))
        contentView = root
        setContentSize(NSSize(width: Self.width, height: stack.fittingSize.height))
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func present(id: String, name: String, email: String?, avatar url: URL?, near tile: NSRect, appearance: NSAppearance?) {
        overTile = true
        cancelHide()
        self.appearance = appearance
        let same = isVisible && participantID == id
        participantID = id
        self.email = email
        self.name.stringValue = name
        detail.stringValue = email ?? L.noEmail
        detail.textColor = .secondaryLabelColor
        actionButtons.forEach { $0.isEnabled = email != nil }
        if avatarURL != url || !same {
            avatarURL = url
            avatar.image = NSImage(systemSymbolName: "person.crop.circle.fill", accessibilityDescription: nil)
            if let url {
                Avatar.load(url) { [weak self] image in if self?.avatarURL == url { self?.avatar.image = image } }
            }
        }
        tileFrame = tile
        if !same { setFrameOrigin(origin(next: tile)) }
        orderFrontRegardless()
    }

    func tileLeft() {
        overTile = false
        scheduleHide()
    }

    func dismiss() {
        cancelHide()
        overTile = false
        overCard = false
        participantID = nil
        orderOut(nil)
    }

    func showStatus(_ text: String) {
        detail.stringValue = text
        detail.textColor = .systemGreen
    }

    override func mouseEntered(with event: NSEvent) {
        overCard = true
        cancelHide()
    }

    override func mouseExited(with event: NSEvent) {
        overCard = false
        scheduleHide()
    }

    private func cancelHide() {
        hideWork?.cancel()
        hideWork = nil
    }

    private func scheduleHide() {
        cancelHide()
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.overTile, !self.overCard else { return }
            if self.tileFrame.contains(NSEvent.mouseLocation) { return self.scheduleHide() }
            self.dismiss()
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private func origin(next tile: NSRect) -> NSPoint {
        let size = frame.size
        let screen = (NSScreen.screens.first { $0.frame.intersects(tile) } ?? NSScreen.main)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var x = tile.maxX + 8
        if x + size.width > screen.maxX { x = tile.minX - 8 - size.width }
        if x < screen.minX { x = min(tile.maxX, screen.maxX) - size.width - 8 }
        var y = tile.maxY - size.height
        y = min(max(y, screen.minY + 8), screen.maxY - size.height - 8)
        x = min(max(x, screen.minX + 8), screen.maxX - size.width - 8)
        return NSPoint(x: x, y: y)
    }

    @objc private func emailClicked() { if let email { onEmail?(email) } }
    @objc private func scheduleClicked() { if let email { onSchedule?(email) } }
    @objc private func chatClicked() { if let email { onChat?(email) } }

    @objc private func copyClicked() {
        guard let email else { return }
        Self.copy(email)
        showStatus(L.emailCopied)
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
