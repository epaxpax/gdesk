import AppKit
import Carbon.HIToolbox
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var mainWindow: MainWindowController!
    private let calendar = CalendarService()
    private var statusBar: StatusBarController!
    private var unread: [Service: Int] = [:]
    private var pendingURLs: [URL] = []
    private var callActivity: NSObjectProtocol?
    private lazy var switcher = QuickSwitcher()
    private lazy var callPanel = IncomingCallPanel()
    private var previousApp: NSRunningApplication?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = buildMenu()
        installZoomKeys()
        mainWindow = MainWindowController()
        mainWindow.attendeeLookup = { [weak self] url in self?.calendar.attendees(forMeet: url) ?? [] }
        statusBar = StatusBarController(calendar: calendar)

        let join: (URL) -> Void = { [weak self] url in self?.mainWindow.open(url, in: .meet) }
        let open: (Service) -> Void = { [weak self] service in self?.mainWindow.show(service) }
        statusBar.onJoin = join
        statusBar.onOpen = open
        statusBar.onLoad = { [weak self] url, service in self?.mainWindow.open(url, in: service) }
        Notifier.shared.onJoin = join
        Notifier.shared.onOpen = { [weak self] service, target in self?.mainWindow.openTarget(target, in: service) }
        Notifier.shared.onReply = { [weak self] target, text in self?.mainWindow.reply(to: target, text: text) }
        switcher.onOpen = { [weak self] item in self?.mainWindow.openTarget(item.id, in: .chat) }
        switcher.onPopOut = { [weak self] item in self?.mainWindow.popOut(item.id, title: item.name) }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                          object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if let app, app != .current { self?.previousApp = app }
        }
        Notifier.shared.start()

        mainWindow.onUnreadChange = { [weak self] service, count in
            guard let self, service == .mail || service == .chat else { return }
            let previous = self.unread[service]
            self.unread[service] = count
            self.statusBar.setUnread(count, for: service)
            let total = self.unread.values.reduce(0, +)
            NSApp.dockTile.badgeLabel = total > 0 ? "\(total)" : nil
            if let previous, count > previous {
                Notifier.shared.unreadIncreased(for: service, to: count)
            }
        }
        mainWindow.onMessage = { service, title, body, target, icon, quiet in
            guard service == .mail || service == .chat else { return }
            Notifier.shared.message(from: service, title: title, body: body, target: target, icon: icon, quiet: quiet)
        }
        callPanel.onAnswer = { [weak self] in self?.mainWindow.answerCall(true) }
        callPanel.onDecline = { [weak self] in self?.mainWindow.answerCall(false) }
        mainWindow.onRinging = { [weak self] ringing, caller, icon in
            if ringing { self?.callPanel.present(caller: caller, icon: icon) } else { self?.callPanel.orderOut(nil) }
        }
        mainWindow.onChatWarning = { [weak self] text in self?.statusBar.warning = text }
        mainWindow.onChatStatus = { [weak self] status in self?.statusBar.chatStatus = status }
        mainWindow.onChatUnreadList = { [weak self] items in self?.statusBar.chatUnread = items }
        statusBar.onOpenChat = { [weak self] target in self?.mainWindow.openTarget(target, in: .chat) }
        statusBar.onSetStatus = { [weak self] status, minutes in self?.mainWindow.setChatStatus(status, minutes: minutes) }
        mainWindow.onCallStateChange = { [weak self] inCall in
            Notifier.shared.inCall = inCall
            self?.statusBar.inCall = inCall
            if inCall {
                self?.callActivity = ProcessInfo.processInfo.beginActivity(
                    options: [.userInitiated, .latencyCritical, .idleDisplaySleepDisabled], reason: "Google Meet call")
            } else if let activity = self?.callActivity {
                ProcessInfo.processInfo.endActivity(activity)
                self?.callActivity = nil
            }
        }

        if !UserDefaults.standard.bool(forKey: "loginItemConfigured") {
            UserDefaults.standard.set(true, forKey: "loginItemConfigured")
            try? SMAppService.mainApp.register()
        }

        calendar.onChange = { [weak self] in self?.statusBar.refresh() }
        calendar.onAlert = { [weak self] meeting in
            guard CalendarService.fullScreenReminder, self?.mainWindow.inCall == false else { return }
            ReminderWindow.show(meeting, onJoin: join, onOpenCalendar: { open(.calendar) })
        }
        calendar.start()

        HotKeys.shared.register([
            .init(keyCode: kVK_ANSI_M, modifiers: HotKeys.optionCommand) { [weak self] in
                self?.mainWindow.toggleMeetControl("microphone|mikrofon")
            },
            .init(keyCode: kVK_ANSI_V, modifiers: HotKeys.optionCommand) { [weak self] in
                self?.mainWindow.toggleMeetControl("camera|kamera")
            },
            .init(keyCode: kVK_ANSI_J, modifiers: HotKeys.optionCommand) { [weak self] in
                self?.joinNext()
            },
            .init(keyCode: kVK_ANSI_K, modifiers: HotKeys.optionCommand) { [weak self] in
                self?.showSwitcher()
            },
        ])

        mainWindow.showWindow(nil)
        NSApp.activate()
        pendingURLs.forEach(handle)
        pendingURLs = []

        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { Updater.check(interactive: false) }
        UsageStats.start { [weak self] in self?.mainWindow.inCall == false && self?.mainWindow.window?.isVisible == true }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard mainWindow != nil else { return pendingURLs.append(contentsOf: urls) }
        urls.forEach(handle)
    }

    private func handle(_ url: URL) {
        if url.scheme == "gdesk", url.host == "status" {
            let parts = url.pathComponents.filter { $0 != "/" }
            switch parts.first {
            case "dnd": mainWindow.setChatStatus(.dnd, minutes: Int(parts.dropFirst().first ?? "") ?? 480)
            case "away": mainWindow.setChatStatus(.away)
            default: mainWindow.setChatStatus(.active)
            }
            if let previousApp, NSApp.isActive { previousApp.activate() }
            return
        }
        var target = url
        if url.scheme == "gdesk", let host = url.host, !host.isEmpty {
            target = URL(string: "https://" + host + url.path + (url.query.map { "?" + $0 } ?? "")) ?? url
        }
        let unwrapped = GoogleHosts.unwrapRedirect(target)
        if let service = Service.owner(of: unwrapped) {
            mainWindow.open(unwrapped, in: service)
        } else {
            Browser.openExternal(unwrapped)
        }
    }

    private func joinNext() {
        if let url = calendar.nextJoinable?.meetURL {
            mainWindow.open(url, in: .meet)
        } else {
            NSSound.beep()
            mainWindow.show(.calendar)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        mainWindow.showWindow(nil)
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: Actions

    @objc private func selectService(_ sender: NSMenuItem) {
        guard let service = Service(rawValue: sender.tag) else { return }
        mainWindow.show(service)
    }

    @objc private func toggleLoginItem(_ sender: NSMenuItem) {
        let service = SMAppService.mainApp
        if service.status == .enabled {
            try? service.unregister()
        } else {
            try? service.register()
        }
    }

    @objc private func toggleDefaultBrowser(_ sender: NSMenuItem) {
        if Browser.isDefault {
            Browser.restorePrevious()
            return
        }
        let alert = NSAlert()
        alert.messageText = L.defaultBrowserTitle
        alert.informativeText = L.defaultBrowserBody
        alert.addButton(withTitle: L.continueLabel)
        alert.addButton(withTitle: L.cancel)
        if alert.runModal() == .alertFirstButtonReturn { Browser.becomeDefault() }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(toggleLoginItem(_:)):
            item.state = SMAppService.mainApp.status == .enabled ? .on : .off
        case #selector(toggleTextOnlyZoom(_:)):
            item.state = WebPane.textOnlyZoom ? .on : .off
        case #selector(zoomReset(_:)):
            item.title = "\(L.actualSize) (\(Int((mainWindow.currentZoom * 100).rounded()))%)"
        case #selector(toggleDefaultBrowser(_:)):
            item.title = Browser.isDefault ? L.restoreBrowser : L.defaultBrowser
        default:
            break
        }
        return true
    }

    @objc private func checkUpdates(_ sender: Any?) { Updater.check(interactive: true) }
    @objc private func reload(_ sender: Any?) { mainWindow.reloadCurrent() }
    @objc private func quickOpen(_ sender: Any?) { showSwitcher() }
    @objc private func popOutCurrent(_ sender: Any?) {
        if let target = mainWindow.currentChatTarget { mainWindow.popOut(target) } else { NSSound.beep() }
    }
    @objc func routeExternal(_ sender: Any?) {
        if let url = sender as? URL { handle(url) }
    }

    private func showSwitcher() {
        mainWindow.fetchConversations { [weak self] items in
            guard let self else { return }
            if items.isEmpty { self.mainWindow.show(.chat) } else { self.switcher.present(items) }
        }
    }
    private func installZoomKeys() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.mainWindow.window,
                  event.modifierFlags.intersection([.command, .option, .control]) == .command else { return event }
            let keys = [event.characters ?? "", event.charactersIgnoringModifiers ?? ""]
            if keys.contains(where: { ["+", "="].contains($0) }) || event.keyCode == 69 { self.mainWindow.zoom(1) }
            else if keys.contains(where: { ["-", "_"].contains($0) }) || event.keyCode == 78 { self.mainWindow.zoom(-1) }
            else if keys.contains("0") || event.keyCode == 82 { self.mainWindow.zoom(0) }
            else { return event }
            return nil
        }
    }

    @objc private func toggleTextOnlyZoom(_ sender: Any?) {
        WebPane.textOnlyZoom.toggle()
        mainWindow.applyZoomAll()
    }

    @objc private func zoomIn(_ sender: Any?) { mainWindow.zoom(1) }
    @objc private func zoomOut(_ sender: Any?) { mainWindow.zoom(-1) }
    @objc private func zoomReset(_ sender: Any?) { mainWindow.zoom(0) }
    @objc private func closeMeet(_ sender: Any?) { mainWindow.closeMeet() }
    @objc private func detachMeet(_ sender: Any?) { mainWindow.toggleMeetWindow() }
    @objc private func back(_ sender: Any?) { mainWindow.goBack() }
    @objc private func forward(_ sender: Any?) { mainWindow.goForward() }
    @objc private func showMain(_ sender: Any?) { mainWindow.showWindow(nil) }
    @objc private func toggleMic(_ sender: Any?) { mainWindow.toggleMeetControl("microphone|mikrofon") }
    @objc private func toggleCamera(_ sender: Any?) { mainWindow.toggleMeetControl("camera|kamera") }
    @objc private func joinNextAction(_ sender: Any?) { joinNext() }

    // MARK: Menu

    private func buildMenu() -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L.about, action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(withTitle: L.checkUpdates, action: #selector(checkUpdates(_:)), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L.launchAtLogin, action: #selector(toggleLoginItem(_:)), keyEquivalent: "").target = self
        appMenu.addItem(withTitle: L.defaultBrowser, action: #selector(toggleDefaultBrowser(_:)), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L.hide, action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(submenu(appMenu, title: "GDesk"))

        let edit = NSMenu(title: L.edit)
        edit.addItem(withTitle: L.undo, action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: L.redo, action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: L.cut, action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L.copy, action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L.paste, action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: L.selectAll, action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        main.addItem(submenu(edit, title: L.edit))

        let view = NSMenu(title: L.view)
        for service in Service.allCases {
            let item = view.addItem(withTitle: service.title, action: #selector(selectService(_:)), keyEquivalent: "\(service.rawValue + 1)")
            item.target = self
            item.tag = service.rawValue
        }
        view.addItem(.separator())
        view.addItem(withTitle: L.quickOpen, action: #selector(quickOpen(_:)), keyEquivalent: "k").target = self
        let popItem = view.addItem(withTitle: L.openInWindow, action: #selector(popOutCurrent(_:)), keyEquivalent: "o")
        popItem.keyEquivalentModifierMask = [.command, .shift]
        popItem.target = self
        view.addItem(.separator())
        view.addItem(withTitle: L.reload, action: #selector(reload(_:)), keyEquivalent: "r").target = self
        view.addItem(withTitle: L.back, action: #selector(back(_:)), keyEquivalent: "[").target = self
        view.addItem(withTitle: L.forward, action: #selector(forward(_:)), keyEquivalent: "]").target = self
        view.addItem(.separator())
        for (title, action, key) in [(L.zoomIn, #selector(zoomIn(_:)), "+"), (L.zoomOut, #selector(zoomOut(_:)), "-"),
                                     (L.actualSize, #selector(zoomReset(_:)), "0")] {
            let item = view.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
            item.allowsAutomaticKeyEquivalentLocalization = false
        }
        view.addItem(withTitle: L.zoomTextOnly, action: #selector(toggleTextOnlyZoom(_:)), keyEquivalent: "").target = self
        view.addItem(.separator())
        let fullscreen = view.addItem(withTitle: L.fullScreen, action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fullscreen.keyEquivalentModifierMask = [.command, .control]
        main.addItem(submenu(view, title: L.view))

        let call = NSMenu(title: L.call)
        let mic = call.addItem(withTitle: L.toggleMic, action: #selector(toggleMic(_:)), keyEquivalent: "m")
        mic.keyEquivalentModifierMask = [.command, .option]
        mic.target = self
        let cam = call.addItem(withTitle: L.toggleCamera, action: #selector(toggleCamera(_:)), keyEquivalent: "v")
        cam.keyEquivalentModifierMask = [.command, .option]
        cam.target = self
        let next = call.addItem(withTitle: L.joinNext, action: #selector(joinNextAction(_:)), keyEquivalent: "j")
        next.keyEquivalentModifierMask = [.command, .option]
        next.target = self
        let detach = call.addItem(withTitle: L.separateWindow, action: #selector(detachMeet(_:)), keyEquivalent: "d")
        detach.keyEquivalentModifierMask = [.command, .option]
        detach.target = self
        call.addItem(.separator())
        let closeMeet = call.addItem(withTitle: L.closeMeet, action: #selector(closeMeet(_:)), keyEquivalent: "w")
        closeMeet.keyEquivalentModifierMask = [.command, .shift]
        closeMeet.target = self
        main.addItem(submenu(call, title: L.call))

        let windowMenu = NSMenu(title: L.window)
        windowMenu.addItem(withTitle: L.mainWindow, action: #selector(showMain(_:)), keyEquivalent: "0").target = self
        windowMenu.addItem(withTitle: L.minimize, action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: L.close, action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        main.addItem(submenu(windowMenu, title: L.window))
        NSApp.windowsMenu = windowMenu

        return main
    }

    private func submenu(_ menu: NSMenu, title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }
}
