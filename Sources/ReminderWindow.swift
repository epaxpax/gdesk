import AppKit

final class ReminderWindow: NSWindow {
    private static var current: ReminderWindow?

    static func show(_ meeting: Meeting, onJoin: @escaping (URL) -> Void, onOpenCalendar: @escaping () -> Void) {
        current?.orderOut(nil)
        guard let screen = NSScreen.main else { return }
        let window = ReminderWindow(meeting: meeting, screen: screen, onJoin: onJoin, onOpenCalendar: onOpenCalendar)
        current = window
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.25; window.animator().alphaValue = 1 }
    }

    private let meeting: Meeting
    private let onJoin: (URL) -> Void
    private let onOpenCalendar: () -> Void

    private init(meeting: Meeting, screen: NSScreen, onJoin: @escaping (URL) -> Void, onOpenCalendar: @escaping () -> Void) {
        self.meeting = meeting
        self.onJoin = onJoin
        self.onOpenCalendar = onOpenCalendar
        super.init(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        isReleasedWhenClosed = false
        buildUI()
    }

    override var canBecomeKey: Bool { true }

    private func buildUI() {
        let blur = NSVisualEffectView()
        blur.material = .fullScreenUI
        blur.blendingMode = .behindWindow
        blur.state = .active
        contentView = blur

        let icon = NSImageView(image: NSImage(systemSymbolName: "video.fill", accessibilityDescription: nil)!
            .withSymbolConfiguration(.init(pointSize: 72, weight: .semibold))!)
        icon.contentTintColor = .controlAccentColor

        let title = NSTextField(labelWithString: meeting.title)
        title.font = .systemFont(ofSize: 52, weight: .bold)
        title.alignment = .center
        title.lineBreakMode = .byTruncatingTail
        title.maximumNumberOfLines = 2

        let time = meeting.start.formatted(date: .omitted, time: .shortened)
            + " – " + meeting.end.formatted(date: .omitted, time: .shortened)
        let minutes = Int(ceil(meeting.start.timeIntervalSinceNow / 60))
        let subtitle = NSTextField(labelWithString: "\(time)  ·  \(L.startsIn(minutes))")
        subtitle.font = .systemFont(ofSize: 24, weight: .regular)
        subtitle.textColor = .secondaryLabelColor
        subtitle.alignment = .center

        let join = NSButton(title: meeting.meetURL != nil ? L.join : L.open, target: self, action: #selector(joinClicked))
        join.bezelStyle = .rounded
        join.controlSize = .large
        join.keyEquivalent = "\r"
        join.bezelColor = .controlAccentColor
        join.font = .systemFont(ofSize: 18, weight: .semibold)

        let dismiss = NSButton(title: L.dismiss, target: self, action: #selector(dismissClicked))
        dismiss.bezelStyle = .rounded
        dismiss.controlSize = .large
        dismiss.keyEquivalent = "\u{1b}"
        dismiss.font = .systemFont(ofSize: 18)

        let buttons = NSStackView(views: [dismiss, join])
        buttons.spacing = 14

        let stack = NSStackView(views: [icon, title, subtitle, buttons])
        stack.orientation = .vertical
        stack.spacing = 20
        stack.setCustomSpacing(44, after: subtitle)
        stack.edgeInsets = NSEdgeInsets(top: 48, left: 64, bottom: 44, right: 64)
        let card = Glass.wrap(stack, cornerRadius: 36, fallback: .popover)
        blur.addSubview(card)
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: blur.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: blur.centerYAnchor),
            card.widthAnchor.constraint(greaterThanOrEqualToConstant: 560),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 1000),
            join.widthAnchor.constraint(greaterThanOrEqualToConstant: 200),
            dismiss.widthAnchor.constraint(greaterThanOrEqualToConstant: 160),
        ])
    }

    @objc private func joinClicked() {
        dismiss()
        if let url = meeting.meetURL { onJoin(url) } else { onOpenCalendar() }
    }

    @objc private func dismissClicked() {
        dismiss()
    }

    private func dismiss() {
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.2; animator().alphaValue = 0 }) {
            self.orderOut(nil)
            if ReminderWindow.current === self { ReminderWindow.current = nil }
        }
    }
}
