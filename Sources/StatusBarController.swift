import AppKit

final class StatusBarController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let calendar: CalendarService
    private var unread: [Service: Int] = [:]

    var inCall = false { didSet { refresh() } }
    var warning: String? { didSet { refresh() } }
    var chatStatus: ChatStatus? { didSet { if chatStatus != oldValue { refresh() } } }
    var onSetStatus: ((ChatStatus, Int) -> Void)?
    var onOpenChat: ((String) -> Void)?
    var chatUnread: [(id: String, name: String)] = []
    private var appearanceObservation: NSKeyValueObservation?
    private var lastDark: Bool?
    private var lastImageKey: String?
    private var lastTitleKey: String?
    private static var trayCache: [String: NSImage] = [:]
    private static let callTitleKey = "\u{1}call"

    var onOpen: ((Service) -> Void)?
    var onJoin: ((URL) -> Void)?
    var onLoad: ((URL, Service) -> Void)?

    init(calendar: CalendarService) {
        self.calendar = calendar
        super.init()
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        item.button?.imagePosition = .imageLeading
        appearanceObservation = item.button?.observe(\.effectiveAppearance) { [weak self] button, _ in
            DispatchQueue.main.async {
                guard let self, Self.isDark(button) != self.lastDark else { return }
                self.refresh()
            }
        }
        refresh()
    }

    func setUnread(_ count: Int, for service: Service) {
        unread[service] = count
        refresh()
    }

    func refresh() {
        guard let button = item.button else { return }
        let dark = Self.isDark(button)
        lastDark = dark
        let chat = unread[.chat] ?? 0
        let imageKey = "\(chat)|\(String(describing: chatStatus))|\(dark)"
        if imageKey != lastImageKey {
            lastImageKey = imageKey
            button.image = Self.trayImage(chat: chat, status: chatStatus, dark: dark)
        }

        let current = calendar.meetings.first { $0.isNow }
        let left = current.map { " · " + Self.duration($0.end.timeIntervalSinceNow) } ?? ""
        if inCall {
            let key = Self.callTitleKey + left
            guard lastTitleKey != key else { return }
            lastTitleKey = key
            let title = NSMutableAttributedString(string: " ●", attributes: [
                .foregroundColor: NSColor.systemRed, .font: NSFont.systemFont(ofSize: 12),
            ])
            title.append(NSAttributedString(string: " " + L.inCall + left, attributes: [.font: NSFont.menuBarFont(ofSize: 0)]))
            button.attributedTitle = title
            return
        }

        var text = ""
        var color: NSColor?
        if let current {
            text = " " + name(current) + left
        } else if let next = calendar.nextMeeting {
            let seconds = next.start.timeIntervalSinceNow
            if seconds <= Self.countdownWindow {
                text = " " + name(next) + " · " + Self.duration(seconds)
                color = seconds <= 60 ? .systemRed : seconds <= 300 ? .systemOrange : nil
            }
        }
        if warning != nil { text = " ⚠︎" + text }
        let key = text + (color.map { "|\($0)" } ?? "")
        guard key != lastTitleKey else { return }
        lastTitleKey = key
        var attributes: [NSAttributedString.Key: Any] = [.font: NSFont.menuBarFont(ofSize: 0)]
        if let color { attributes[.foregroundColor] = color }
        button.attributedTitle = NSAttributedString(string: text, attributes: attributes)
    }

    private static let countdownWindow: TimeInterval = 30 * 60

    static var hideMeetingTitles: Bool {
        get { UserDefaults.standard.bool(forKey: "hideMeetingTitles") }
        set { UserDefaults.standard.set(newValue, forKey: "hideMeetingTitles") }
    }

    private func name(_ meeting: Meeting) -> String {
        Self.hideMeetingTitles ? L.meeting : Self.short(meeting.title)
    }

    private static func duration(_ seconds: TimeInterval) -> String {
        let minutes = max(1, Int(ceil(seconds / 60)))
        return minutes < 60 ? "\(minutes) \(L.min)" : "\(minutes / 60) \(L.hour) \(minutes % 60) \(L.min)"
    }

    private static func isDark(_ view: NSView) -> Bool {
        view.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    static func trayImage(chat: Int, status: ChatStatus?, dark: Bool) -> NSImage {
        let key = "\(chat)|\(String(describing: status))|\(dark)"
        if let cached = trayCache[key] { return cached }
        if trayCache.count > 64 { trayCache.removeAll() }
        let height: CGFloat = 18
        let ink: NSColor = dark ? .white : .black
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
            .applying(.init(paletteColors: [ink]))
        let bubble = NSImage(systemSymbolName: "bubble.left.fill", accessibilityDescription: L.chat)?
            .withSymbolConfiguration(config) ?? NSImage()
        let count = chat > 0 ? NSAttributedString(string: chat > 99 ? "99+" : "\(chat)", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold), .foregroundColor: ink,
        ]) : nil
        let bubbleWidth = bubble.size.width + 3
        let width = bubbleWidth + (count.map { 4 + ceil($0.size().width) } ?? 0)
        let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
            let b = bubble.size
            bubble.draw(in: NSRect(x: 0, y: (height - b.height) / 2, width: b.width, height: b.height))
            if let status {
                let dot = NSRect(x: b.width - 6, y: 1, width: 8, height: 8)
                NSGraphicsContext.current?.compositingOperation = .clear
                NSBezierPath(ovalIn: dot.insetBy(dx: -1.5, dy: -1.5)).fill()
                NSGraphicsContext.current?.compositingOperation = .sourceOver
                status.color.setFill()
                NSBezierPath(ovalIn: dot).fill()
            }
            if let count {
                let size = count.size()
                count.draw(at: NSPoint(x: bubbleWidth + 4, y: (height - size.height) / 2))
            }
            return true
        }
        image.isTemplate = false
        trayCache[key] = image
        return image
    }

    private static func short(_ text: String) -> String {
        text.count > 22 ? String(text.prefix(21)) + "…" : text
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if let warning {
            menu.addItem(action(warning, symbol: "exclamationmark.triangle") { [weak self] in self?.onOpen?(.chat) })
            menu.addItem(.separator())
        }
        addStatus(to: menu)
        menu.addItem(.separator())
        addMeetings(to: menu)
        menu.addItem(.separator())

        for service in [Service.mail, .chat] {
            let count = unread[service] ?? 0
            let title = "\(service.title): " + (count > 0 ? L.unread(count) : L.noUnread())
            let entry = action(title, symbol: service.symbol) { [weak self] in self?.onOpen?(service) }
            if count > 0 { entry.badge = NSMenuItemBadge(count: count) }
            menu.addItem(entry)
            if service == .chat {
                for conversation in chatUnread where !conversation.name.isEmpty {
                    let item = action(conversation.name, symbol: conversation.id.hasPrefix("dm/") ? "person.fill" : "number") { [weak self] in
                        self?.onOpenChat?(conversation.id)
                    }
                    item.indentationLevel = 1
                    menu.addItem(item)
                }
            }
        }

        menu.addItem(.separator())
        menu.addItem(action(L.newEmail, symbol: "square.and.pencil") { [weak self] in
            self?.onLoad?(URL(string: "https://mail.google.com/mail/u/0/#inbox?compose=new")!, .mail)
        })
        menu.addItem(action(L.newEvent, symbol: "calendar.badge.plus") { [weak self] in
            self?.onLoad?(URL(string: "https://calendar.google.com/calendar/u/0/r/eventedit")!, .calendar)
        })
        menu.addItem(action(L.instantMeeting, symbol: "video.badge.plus") { [weak self] in
            self?.onLoad?(URL(string: "https://meet.google.com/new")!, .meet)
        })
        menu.addItem(action(L.searchDrive, symbol: "magnifyingglass") { [weak self] in self?.searchDrive() })

        menu.addItem(.separator())
        let reminder = action(L.fullScreenReminder, symbol: "rectangle.inset.filled") {
            CalendarService.fullScreenReminder.toggle()
        }
        reminder.state = CalendarService.fullScreenReminder ? .on : .off
        menu.addItem(reminder)
        let hide = action(L.hideMeetingTitles, symbol: "eye.slash") { [weak self] in
            Self.hideMeetingTitles.toggle()
            self?.refresh()
        }
        hide.state = Self.hideMeetingTitles ? .on : .off
        menu.addItem(hide)
        let mute = action(L.muteDuringCalls, symbol: "bell.slash") { Notifier.muteDuringCalls.toggle() }
        mute.state = Notifier.muteDuringCalls ? .on : .off
        menu.addItem(mute)
        let autoDND = action(L.autoDND, symbol: "minus.circle") { MainWindowController.autoDND.toggle() }
        autoDND.state = MainWindowController.autoDND ? .on : .off
        menu.addItem(autoDND)
        let joinMic = action(L.joinMicMuted, symbol: "mic.slash") { MainWindowController.joinMicMuted.toggle() }
        joinMic.state = MainWindowController.joinMicMuted ? .on : .off
        menu.addItem(joinMic)
        let joinCam = action(L.joinCameraOff, symbol: "video.slash") { MainWindowController.joinCameraOff.toggle() }
        joinCam.state = MainWindowController.joinCameraOff ? .on : .off
        menu.addItem(joinCam)
        let stats = action(L.usageStats, symbol: "chart.bar") { UsageStats.isEnabled.toggle() }
        stats.state = UsageStats.isEnabled ? .on : .off
        menu.addItem(stats)

        menu.addItem(.separator())
        menu.addItem(action(L.openGDesk, symbol: "macwindow", key: "o") { [weak self] in
            self?.onOpen?(.calendar)
        })
        menu.addItem(action(L.quit, symbol: "power", key: "q") { NSApp.terminate(nil) })
    }

    private func searchDrive() {
        let alert = NSAlert()
        alert.messageText = L.searchDrive.replacingOccurrences(of: "…", with: "")
        let field = NSSearchField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        alert.accessoryView = field
        alert.addButton(withTitle: L.search)
        alert.addButton(withTitle: L.cancel)
        alert.window.initialFirstResponder = field
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let query = field.stringValue.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty, var components = URLComponents(string: "https://drive.google.com/drive/u/0/search") else { return }
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { return }
        onLoad?(url, .drive)
    }

    private func addMeetings(to menu: NSMenu) {
        switch calendar.access {
        case .denied:
            menu.addItem(action(L.grantCalendar, symbol: "lock") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
            })
            return
        case .unknown:
            menu.addItem(header(L.loadingCalendar))
            return
        case .granted:
            break
        }

        let cal = Calendar.current
        let today = calendar.meetings.filter { cal.isDateInToday($0.start) || $0.isNow }
        let tomorrow = calendar.meetings.filter { cal.isDateInTomorrow($0.start) && !$0.isNow }

        menu.addItem(header(L.today))
        if today.isEmpty {
            menu.addItem(disabled(L.noMoreMeetings))
        }
        today.forEach { menu.addItem(meetingItem($0)) }

        if !tomorrow.isEmpty {
            menu.addItem(.separator())
            menu.addItem(header(L.tomorrow))
            tomorrow.prefix(6).forEach { menu.addItem(meetingItem($0)) }
        }

        if !calendar.hasGoogleCalendar {
            menu.addItem(action(L.addGoogleAccount, symbol: "person.crop.circle.badge.plus") {
                CalendarService.openInternetAccounts()
            })
        }
    }

    private func meetingItem(_ meeting: Meeting) -> NSMenuItem {
        let time = meeting.start.formatted(date: .omitted, time: .shortened)
            + "–" + meeting.end.formatted(date: .omitted, time: .shortened)
        let title = NSMutableAttributedString(
            string: time + "  ",
            attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular),
                         .foregroundColor: NSColor.secondaryLabelColor])
        title.append(NSAttributedString(
            string: meeting.title,
            attributes: [.font: NSFont.systemFont(ofSize: 13, weight: meeting.isNow ? .semibold : .regular)]))

        let entry: NSMenuItem
        if let url = meeting.meetURL {
            entry = action("", symbol: meeting.isNow ? "video.fill" : "video") { [weak self] in self?.onJoin?(url) }
            entry.toolTip = "\(L.join): " + url.absoluteString
        } else {
            entry = action("", symbol: "calendar") { [weak self] in self?.onOpen?(.calendar) }
        }
        entry.attributedTitle = title
        return entry
    }

    private func addStatus(to menu: NSMenu) {
        menu.addItem(header(L.status))
        let automatic = action(L.statusAutomatic, symbol: "circle.fill") { [weak self] in self?.onSetStatus?(.active, 0) }
        automatic.state = chatStatus == .active ? .on : .off
        let dnd = NSMenuItem(title: L.statusDND, action: nil, keyEquivalent: "")
        dnd.image = NSImage(systemSymbolName: "minus.circle.fill", accessibilityDescription: nil)
        dnd.state = chatStatus == .dnd ? .on : .off
        let durations = NSMenu()
        for minutes in [30, 60, 120, 240, 480] {
            durations.addItem(action(L.duration(minutes), symbol: "clock") { [weak self] in self?.onSetStatus?(.dnd, minutes) })
        }
        dnd.submenu = durations
        let away = action(L.statusAway, symbol: "moon.fill") { [weak self] in self?.onSetStatus?(.away, 0) }
        away.state = chatStatus == .away ? .on : .off
        for (entry, status) in [(automatic, ChatStatus.active), (dnd, .dnd), (away, .away)] {
            entry.image = entry.image?.withSymbolConfiguration(.init(paletteColors: [status.color]))
            menu.addItem(entry)
        }
    }

    private func header(_ title: String) -> NSMenuItem {
        NSMenuItem.sectionHeader(title: title)
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        entry.isEnabled = false
        return entry
    }

    private func action(_ title: String, symbol: String, key: String = "", handler: @escaping () -> Void) -> NSMenuItem {
        let entry = ClosureMenuItem(title: title, key: key, handler: handler)
        entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return entry
    }
}

private final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, key: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        target = self
    }

    required init(coder: NSCoder) { fatalError() }

    @objc private func fire() { handler() }
}

enum ChatStatus {
    case active, away, dnd

    init?(label: String) {
        let text = label.lowercased()
        if text.contains("do not disturb") || text.contains("ne zavarjanak") { self = .dnd }
        else if text.contains("away") || text.contains("távol") || text.contains("nincs a gépnél") { self = .away }
        else if text.contains("active") || text.contains("aktív") || text.contains("automatic") { self = .active }
        else { return nil }
    }

    var color: NSColor {
        switch self {
        case .active: return .systemGreen
        case .away: return .systemYellow
        case .dnd: return .systemRed
        }
    }
}
