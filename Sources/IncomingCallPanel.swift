import AppKit

final class IncomingCallPanel: NSPanel {
    var onAnswer: (() -> Void)?
    var onDecline: (() -> Void)?

    private let avatar = NSImageView()
    private let name = NSTextField(labelWithString: "")
    private var avatarURL: URL?
    private lazy var ringtone: NSSound? = {
        let tone = URL(fileURLWithPath: "/System/Library/PrivateFrameworks/ToneLibrary.framework/Versions/A/Resources/Ringtones/Opening.m4r")
        let sound = NSSound(contentsOf: tone, byReference: true) ?? NSSound(named: "Submarine")
        sound?.loops = true
        return sound
    }()

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 360, height: 92),
                   styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .statusBar
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true

        avatar.wantsLayer = true
        avatar.layer?.cornerRadius = 22
        avatar.layer?.masksToBounds = true
        avatar.imageScaling = .scaleProportionallyUpOrDown
        name.font = .systemFont(ofSize: 15, weight: .semibold)
        name.lineBreakMode = .byTruncatingTail
        let subtitle = NSTextField(labelWithString: L.incomingCall)
        subtitle.font = .systemFont(ofSize: 12)
        subtitle.textColor = .secondaryLabelColor
        let decline = Self.roundButton("phone.down.fill", color: .systemRed, tooltip: L.declineCall, target: self, action: #selector(declineClicked))
        let answer = Self.roundButton("phone.fill", color: .systemGreen, tooltip: L.answerCall, target: self, action: #selector(answerClicked))

        let content = NSView()
        for view in [avatar, name, subtitle, decline, answer] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 18),
            avatar.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            avatar.widthAnchor.constraint(equalToConstant: 44),
            avatar.heightAnchor.constraint(equalToConstant: 44),
            name.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 12),
            name.trailingAnchor.constraint(lessThanOrEqualTo: decline.leadingAnchor, constant: -10),
            name.bottomAnchor.constraint(equalTo: content.centerYAnchor, constant: -1),
            subtitle.leadingAnchor.constraint(equalTo: name.leadingAnchor),
            subtitle.topAnchor.constraint(equalTo: content.centerYAnchor, constant: 2),
            answer.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -18),
            answer.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            decline.trailingAnchor.constraint(equalTo: answer.leadingAnchor, constant: -12),
            decline.centerYAnchor.constraint(equalTo: content.centerYAnchor),
        ])
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let glass = Glass.wrap(content, cornerRadius: 22)
        let root = NSView()
        root.addSubview(glass)
        glass.pinEdges(to: root)
        contentView = root
    }

    private static func roundButton(_ symbol: String, color: NSColor, tooltip: String, target: AnyObject, action: Selector) -> NSButton {
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip)?
            .withSymbolConfiguration(.init(pointSize: 17, weight: .semibold))
        let button = NSButton(image: image ?? NSImage(), target: target, action: action)
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.backgroundColor = color.cgColor
        button.layer?.cornerRadius = 22
        button.contentTintColor = .white
        button.toolTip = tooltip
        button.widthAnchor.constraint(equalToConstant: 44).isActive = true
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        return button
    }

    func present(caller: String, icon: URL?) {
        name.stringValue = caller.isEmpty ? L.incomingCall : caller
        avatar.image = NSImage(systemSymbolName: "person.crop.circle.fill", accessibilityDescription: nil)
        avatarURL = icon
        if let icon {
            Avatar.load(icon) { [weak self] image in if self?.avatarURL == icon { self?.avatar.image = image } }
        }
        if let screen = NSScreen.main?.visibleFrame {
            setFrameOrigin(NSPoint(x: screen.maxX - frame.width - 16, y: screen.maxY - frame.height - 16))
        }
        orderFrontRegardless()
        if ringtone?.isPlaying != true { ringtone?.play() }
    }

    override func orderOut(_ sender: Any?) {
        ringtone?.stop()
        super.orderOut(sender)
    }

    @objc private func answerClicked() { orderOut(nil); onAnswer?() }
    @objc private func declineClicked() { orderOut(nil); onDecline?() }
}
