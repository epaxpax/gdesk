import AppKit

final class QuickSwitcher: NSPanel, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    typealias Conversation = MainWindowController.Conversation

    var onOpen: ((Conversation) -> Void)?
    var onPopOut: ((Conversation) -> Void)?

    private let field = NSSearchField()
    private let table = NSTableView()
    private var all: [Conversation] = []
    private var shown: [Conversation] = []

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 520, height: 380),
                   styleMask: [.titled, .fullSizeContentView, .closable],
                   backing: .buffered, defer: false)
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
        isMovableByWindowBackground = true
        level = .floating
        hidesOnDeactivate = true
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        field.placeholderString = L.searchConversations
        field.font = .systemFont(ofSize: 18)
        field.controlSize = .large
        field.focusRingType = .none
        field.delegate = self
        field.translatesAutoresizingMaskIntoConstraints = false

        let column = NSTableColumn(identifier: .init("c"))
        table.addTableColumn(column)
        table.headerView = nil
        table.rowHeight = 40
        table.style = .inset
        table.selectionHighlightStyle = .regular
        table.backgroundColor = .clear
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.doubleAction = #selector(openSelected)
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSView()
        stack.addSubview(field)
        stack.addSubview(scroll)
        NSLayoutConstraint.activate([
            field.topAnchor.constraint(equalTo: stack.topAnchor, constant: 18),
            field.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: 16),
            field.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -16),
            scroll.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 10),
            scroll.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: 8),
            scroll.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -8),
            scroll.bottomAnchor.constraint(equalTo: stack.bottomAnchor, constant: -8),
        ])
        let glass = Glass.wrap(stack, cornerRadius: 18, fallback: .hudWindow)
        let root = NSView()
        root.addSubview(glass)
        glass.pinEdges(to: root)
        contentView = root
        isOpaque = false
        backgroundColor = .clear
    }

    override var canBecomeKey: Bool { true }

    func present(_ conversations: [Conversation]) {
        all = conversations.sorted { $0.unread && !$1.unread }
        field.stringValue = ""
        filter()
        if let screen = NSScreen.main?.visibleFrame {
            setFrameOrigin(NSPoint(x: screen.midX - frame.width / 2, y: screen.midY - frame.height / 2 + screen.height / 6))
        }
        makeKeyAndOrderFront(nil)
        NSApp.activate()
        makeFirstResponder(field)
    }

    private func filter() {
        let query = field.stringValue.trimmingCharacters(in: .whitespaces)
        shown = query.isEmpty ? all : all.filter {
            $0.name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
        table.reloadData()
        if !shown.isEmpty { table.selectRowIndexes([0], byExtendingSelection: false) }
    }

    func controlTextDidChange(_ obj: Notification) { filter() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(moveDown(_:)): move(1)
        case #selector(moveUp(_:)): move(-1)
        case #selector(insertNewline(_:)):
            NSEvent.modifierFlags.contains(.command) ? popOutSelected() : openSelected()
        case #selector(cancelOperation(_:)): orderOut(nil)
        default: return false
        }
        return true
    }

    private func move(_ delta: Int) {
        guard !shown.isEmpty else { return }
        let row = max(0, min(shown.count - 1, table.selectedRow + delta))
        table.selectRowIndexes([row], byExtendingSelection: false)
        table.scrollRowToVisible(row)
    }

    @objc private func openSelected() {
        guard shown.indices.contains(table.selectedRow) else { return }
        orderOut(nil)
        onOpen?(shown[table.selectedRow])
    }

    private func popOutSelected() {
        guard shown.indices.contains(table.selectedRow) else { return }
        orderOut(nil)
        onPopOut?(shown[table.selectedRow])
    }

    func numberOfRows(in tableView: NSTableView) -> Int { shown.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let item = shown[row]
        let cell = tableView.makeView(withIdentifier: ConversationCell.id, owner: nil) as? ConversationCell ?? ConversationCell()
        cell.configure(item)
        return cell
    }
}

private final class ConversationCell: NSTableCellView {
    static let id = NSUserInterfaceItemIdentifier("conversation")
    private let avatar = NSImageView()
    private let name = NSTextField(labelWithString: "")
    private let kind = NSTextField(labelWithString: "")
    private var avatarURL: URL?

    init() {
        super.init(frame: .zero)
        identifier = Self.id
        avatar.wantsLayer = true
        avatar.layer?.cornerRadius = 13
        avatar.layer?.masksToBounds = true
        name.lineBreakMode = .byTruncatingTail
        kind.font = .systemFont(ofSize: 11)
        kind.textColor = .secondaryLabelColor
        textField = name
        imageView = avatar
        for view in [avatar, name, kind] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            avatar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            avatar.centerYAnchor.constraint(equalTo: centerYAnchor),
            avatar.widthAnchor.constraint(equalToConstant: 26),
            avatar.heightAnchor.constraint(equalToConstant: 26),
            name.leadingAnchor.constraint(equalTo: avatar.trailingAnchor, constant: 10),
            name.centerYAnchor.constraint(equalTo: centerYAnchor),
            kind.leadingAnchor.constraint(greaterThanOrEqualTo: name.trailingAnchor, constant: 8),
            kind.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            kind.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(_ item: QuickSwitcher.Conversation) {
        name.stringValue = item.name
        name.font = .systemFont(ofSize: 14, weight: item.unread ? .bold : .regular)
        kind.stringValue = item.isSpace ? L.space : item.isGroup ? L.group : L.directMessage
        avatarURL = item.avatar
        avatar.image = NSImage(systemSymbolName: item.isSpace ? "person.3.fill" : "person.crop.circle.fill", accessibilityDescription: nil)
        guard let url = item.avatar else { return }
        Avatar.load(url) { [weak self] image in if self?.avatarURL == url { self?.avatar.image = image } }
    }
}
