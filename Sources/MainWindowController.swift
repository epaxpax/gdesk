import AppKit
import WebKit
import Network

final class MainWindowController: NSWindowController, WebPaneRouter, NSToolbarDelegate, NSToolbarItemValidation {
    private var panes: [Service: WebPane] = [:]
    private var buttons: [Service: SidebarButton] = [:]
    private let container = NSView()
    private let progressBar = ProgressBar()
    private var progressObservation: NSKeyValueObservation?
    private(set) var current: Service = .chat

    var onUnreadChange: ((Service, Int) -> Void)?
    var onMessage: ((Service, String, String, String?, URL?, Bool) -> Void)?
    var onChatUnreadList: (([(id: String, name: String)]) -> Void)?
    private(set) var chatStatus: ChatStatus?
    private var autoDNDActive = false
    private var popouts: [String: ChatPopout] = [:]

    static var autoDND: Bool {
        get { UserDefaults.standard.object(forKey: "autoDNDInCall") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "autoDNDInCall") }
    }
    static var joinMicMuted: Bool {
        get { UserDefaults.standard.object(forKey: "joinMicMuted") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "joinMicMuted") }
    }
    static var joinCameraOff: Bool {
        get { UserDefaults.standard.object(forKey: "joinCameraOff") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "joinCameraOff") }
    }
    var onChatWarning: ((String?) -> Void)?
    var onChatStatus: ((ChatStatus?) -> Void)?
    private var chatWarning: String?
    private var lastChatRescue = Date.distantPast
    var onCallStateChange: ((Bool) -> Void)?

    private(set) var inCall = false
    private var meetCall = false
    private let systemMic = SystemMic()
    private var chatCall = false
    private var chatCallFrames = Set<String>()
    private var lastTransfer = Date.distantPast
    private var anyCall: Bool { meetCall || chatCall || Date().timeIntervalSince(lastTransfer) < 15 }
    private var callTimer: Timer?
    private var hibernateTimer: Timer?
    private var memoryPressure: DispatchSourceMemoryPressure?
    private var hiddenSince: [Service: Date] = [:]
    private static let hibernatable: Set<Service> = [.calendar, .mail, .meet, .drive]
    private static let recycleGrowthMB = 600
    private static let recycleAfter: TimeInterval = 1800
    private var inactiveSince: Date?
    private var sleptAt: Date?
    let mailFeed = MailFeed()
    private var feedUnread = 0
    private static let hibernateAfter: TimeInterval = 600
    private static let leaveButton = "[jsname=\"CQylAd\"]"
    private lazy var miniPanel: MiniMeetPanel = {
        let panel = MiniMeetPanel()
        panel.onExpand = { [weak self] in self?.show(.meet) }
        panel.onMic = { [weak self] in self?.toggleMeetControl("microphone|mikrofon") }
        panel.onCamera = { [weak self] in self?.toggleMeetControl("camera|kamera") }
        panel.onLeave = { [weak self] in
            let js = "(() => { const b = document.querySelector('\(Self.leaveButton)'); if (!b) return false; b.click(); return true; })()"
            self?.panes[.meet]?.webView.evaluateJavaScript(js) { result, _ in
                guard (result as? Bool) != true, let self, let pane = self.panes[.meet] else { return }
                pane.loadHome()
                self.meetCall = false
                self.setInCall(self.anyCall)
            }
        }
        return panel
    }()
    private var meetInMini = false
    var attendeeLookup: ((URL?) -> [Attendee])?
    private lazy var participantCard: ParticipantCard = {
        let card = ParticipantCard()
        card.onEmail = { [weak self] email in self?.composeEmail(to: email) }
        card.onSchedule = { [weak self] email in self?.scheduleMeeting(with: email) }
        card.onChat = { [weak self] email in self?.startChat(with: email) }
        return card
    }()
    private var lastNonMeet: Service = .chat

    private var startupQueue: [Service] = []

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        window.title = "GDesk"
        window.titleVisibility = .visible
        window.toolbarStyle = .unified
        window.minSize = NSSize(width: 800, height: 500)
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        super.init(window: window)
        buildUI()
        if !window.setFrameUsingName("MainWindow") || window.frame.height < 500 {
            window.setContentSize(NSSize(width: 1280, height: 820))
            window.center()
        }
        window.setFrameAutosaveName("MainWindow")
        select(.chat)
        callTimer = Timer.repeating(3) { [weak self] in self?.pollCall() }
        mailFeed.onUpdate = { [weak self] count, fresh in
            guard let self else { return }
            for entry in fresh.prefix(3) { self.onMessage?(.mail, entry.author, entry.title, entry.link, nil, true) }
            self.feedUnread = count
            self.updateMailBadge()
        }
        mailFeed.start()
        systemMic.onChange = { [weak self] muted in self?.syncMeetMic(muted: muted) }
        systemMic.start()
        hibernateTimer = Timer.repeating(60) { [weak self] in
            self?.hibernateIdle()
            self?.checkChatHealth()
        }
        let pressure = DispatchSource.makeMemoryPressureSource(eventMask: [.warning, .critical], queue: .main)
        pressure.setEventHandler { [weak self] in self?.relieveMemory() }
        pressure.resume()
        memoryPressure = pressure
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(didWake),
                                                          name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(willSleep),
                                                          name: NSWorkspace.willSleepNotification, object: nil)
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.inactiveSince = Date()
                self?.participantCard.dismiss()
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.inactiveSince = nil }
        }
        for name in [NSWindow.willCloseNotification, NSWindow.willMiniaturizeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(mainWindowWillGoAway), name: name, object: window)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(mainWindowWillGoAway),
                                               name: NSApplication.didHideNotification, object: nil)
    }

    @objc private func mainWindowWillGoAway() {
        if meetCall && current == .meet { moveMeetToMini() }
    }

    @objc private func willSleep() {
        sleptAt = Date()
    }

    @objc private func didWake() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.mailFeed.refresh() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in self?.checkChatHealth() }
        guard let slept = sleptAt, Date().timeIntervalSince(slept) > 120 else { return }
        sleptAt = nil
        Self.whenOnline(timeout: 60) { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self?.reloadChatAfterWake() }
        }
    }

    private static func whenOnline(timeout: TimeInterval, _ action: @escaping @MainActor () -> Void) {
        let monitor = NWPathMonitor()
        var fired = false
        let fire: @MainActor () -> Void = {
            guard !fired else { return }
            fired = true
            monitor.cancel()
            action()
        }
        monitor.pathUpdateHandler = { path in
            guard path.status == .satisfied else { return }
            DispatchQueue.main.async { MainActor.assumeIsolated { fire() } }
        }
        monitor.start(queue: .main)
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { MainActor.assumeIsolated { fire() } }
    }

    private func reloadChatAfterWake() {
        guard !inCall else { return }
        for popout in popouts.values { popout.reloadAfterWake() }
        guard let chat = panes[.chat], chat.isLoaded else { return }
        chat.hasUnsavedWork { [weak self] busy in
            guard !busy, let self, !self.inCall else { return }
            WebPane.log.notice("reload chat after wake")
            chat.reloadAfterWake()
        }
    }

    private func hibernateIdle() {
        let now = Date()
        if mailFeed.hasFailed, let mail = panes[.mail], !mail.isLoaded {
            WebPane.log.notice("mailfeed down, waking Levelek")
            mail.loadHome()
        }
        for pane in panes.values where pane.isLoaded && pane.baselineMB == nil {
            if now.timeIntervalSince(pane.loadedAt) > 180 { pane.baselineMB = pane.processFootprintMB }
        }
        if let since = inactiveSince, now.timeIntervalSince(since) > Self.recycleAfter,
           current != .meet, let pane = panes[current], pane.isLoaded {
            recycleIfBloated(current, pane)
        }
        for (service, pane) in panes where service != current && pane.isLoaded {
            guard let since = hiddenSince[service] else { hiddenSince[service] = now; continue }
            let idle = now.timeIntervalSince(since)
            if Self.hibernatable.contains(service) {
                let limit = service == .meet ? 60 : Self.hibernateAfter
                if idle > limit { hibernateIfIdle(service, pane) }
            } else if idle > Self.recycleAfter {
                recycleIfBloated(service, pane)
            }
        }
    }

    private func recycleIfBloated(_ service: Service, _ pane: WebPane) {
        guard !inCall, let base = pane.baselineMB, let mb = pane.processFootprintMB,
              mb > base + Self.recycleGrowthMB else { return }
        pane.hasUnsavedWork { [weak self] busy in
            guard !busy, let self, !self.inCall else { return }
            WebPane.log.notice("recycle \(service.title, privacy: .public) \(mb)MB base \(base)MB")
            if service != self.current { self.hiddenSince[service] = Date() }
            pane.loadHome()
        }
    }

    private func hibernateIfIdle(_ service: Service, _ pane: WebPane) {
        guard !(service == .meet && (meetCall || meetInMini)), !(service == .mail && !mailFeed.isHealthy) else { return }
        pane.hasUnsavedWork { [weak self] busy in
            guard !busy, let self, self.current != service, pane.isLoaded else { return }
            pane.hibernate()
        }
    }

    private func relieveMemory() {
        WebPane.log.notice("memory pressure")
        for (service, pane) in panes where service != current && service != .chat && pane.isLoaded {
            hibernateIfIdle(service, pane)
        }
    }

    private static let chatHealthJS = "window.__gdeskWatcher === true"

    private func checkChatHealth() {
        guard let chat = panes[.chat], chat.isLoaded else { return setChatWarning(nil) }
        if chat.isOnSignInPage { return setChatWarning(L.chatSignedOut) }
        if chatWarning == L.chatSignedOut { setChatWarning(nil) }
        guard Date().timeIntervalSince(chat.loadedAt) > 90 else { return }
        var answered = false
        chat.webView.evaluateJavaScript(Self.chatHealthJS) { [weak self] result, _ in
            answered = true
            if (result as? Bool) == true { self?.setChatWarning(nil) } else { self?.rescueChat() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            if !answered { self?.rescueChat() }
        }
    }

    private func rescueChat() {
        guard let chat = panes[.chat], !chat.isOnSignInPage else { return }
        WebPane.log.notice("chat watcher not alive")
        setChatWarning(L.chatNotResponding)
        guard !inCall, Date().timeIntervalSince(lastChatRescue) > 600 else { return }
        lastChatRescue = Date()
        chat.loadHome()
    }

    private func setChatWarning(_ text: String?) {
        guard text != chatWarning else { return }
        chatWarning = text
        if let text { Notifier.shared.warning(text) }
        onChatWarning?(text)
    }

    private func pollCall() {
        guard let pane = panes[.meet], pane.isLoaded, let url = pane.webView.url,
              url.host == "meet.google.com", url.path.count > 1, url.path != "/home", url.path != "/landing"
        else { meetCall = false; return setInCall(anyCall) }
        pane.webView.evaluateJavaScript(meetCall ? Self.stillInCallJS : Self.inCallJS) { [weak self] result, _ in
            guard let self else { return }
            let joined = (result as? Bool) == true && !self.meetCall
            self.meetCall = (result as? Bool) == true
            if joined && self.systemMic.isMuted { self.syncMeetMic(muted: true) }
            self.setInCall(self.anyCall)
            self.refreshMiniControls()
        }
    }

    private static let controlStateJS = """
    (() => { const f = (re) => { const b = [...document.querySelectorAll('[data-is-muted]')]
        .find(e => re.test(e.getAttribute('aria-label') || '')); return b ? b.getAttribute('data-is-muted') === 'true' : null; };
      const tiles = [...document.querySelectorAll('[data-participant-id]')].map(e => e.getBoundingClientRect()).filter(r => r.width > 0);
      const bar = [document.querySelector('[jsname="EaZ7Cc"]'), document.querySelector('[jsname="vNB5le"]')]
        .map(e => e?.getBoundingClientRect()).filter(r => r && r.height > 0).sort((a, b) => a.top - b.top)[0];
      const top = tiles.length ? Math.max(0, Math.min(...tiles.map(r => r.top)) - 4) : 0;
      const bottom = bar && bar.height > 0 ? Math.max(0, innerHeight - bar.top) : 0;
      return JSON.stringify({ mic: f(/microphone|mikrofon/i), cam: f(/camera|kamera/i), top, bottom }); })()
    """

    private func refreshMiniControls() {
        guard meetInMini else { return }
        panes[.meet]?.webView.evaluateJavaScript(Self.controlStateJS) { [weak self] result, _ in
            guard let text = result as? String, let data = text.data(using: .utf8),
                  let state = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
            guard let self else { return }
            self.miniPanel.update(micMuted: state["mic"] as? Bool, cameraOff: state["cam"] as? Bool)
            let zoom = self.panes[.meet]?.webView.pageZoom ?? 1
            self.miniPanel.crop(top: CGFloat(state["top"] as? Double ?? 0) * zoom,
                                bottom: CGFloat(state["bottom"] as? Double ?? 0) * zoom)
        }
    }

    private func setInCall(_ value: Bool) {
        if !meetCall && meetInMini { moveMeetBack() }
        if !meetCall { participantCard.dismiss() }
        guard value != inCall else { return }
        inCall = value
        onCallStateChange?(value)
        updateAppearance()
        updateMeetChatDot()
        if value, Self.autoDND, chatStatus == .active {
            autoDNDActive = true
            setChatStatus(.dnd, minutes: 240)
        } else if !value, autoDNDActive {
            autoDNDActive = false
            if chatStatus != .away { setChatStatus(.active) }
        }
    }

    private func updateAppearance() {
        window?.appearance = NSAppearance(named: current == .meet && meetCall ? .darkAqua : .aqua)
    }

    private func moveMeetToMini() {
        guard !meetInMini, let webView = panes[.meet]?.webView else { return }
        meetInMini = true
        miniPanel.adopt(webView)
    }

    func toggleMeetWindow() {
        guard meetCall else { NSSound.beep(); return }
        if meetInMini { miniPanel.setDetached(!miniPanel.isDetached); return }
        if current == .meet { select(lastNonMeet) } else { moveMeetToMini() }
        miniPanel.setDetached(true)
    }

    private func moveMeetBack() {
        guard meetInMini, let webView = panes[.meet]?.webView else { return }
        meetInMini = false
        miniPanel.orderOut(nil)
        webView.removeFromSuperview()
        container.addSubview(webView, positioned: .below, relativeTo: progressBar)
        webView.pinEdges(to: container)
        webView.isHidden = current != .meet
    }

    private func syncMeetMic(muted: Bool) {
        guard meetCall else { return }
        WebPane.log.notice("system mic \(muted ? "muted" : "unmuted", privacy: .public), syncing Meet")
        let js = """
        (() => { const b = [...document.querySelectorAll('[data-is-muted]')].find(e =>
            /microphone|mikrofon/i.test(e.getAttribute('aria-label') || ''));
          if (!b || (b.getAttribute('data-is-muted') === 'true') === \(muted)) return; b.click(); })()
        """
        panes[.meet]?.webView.evaluateJavaScript(js) { [weak self] _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.refreshMiniControls() }
        }
    }

    func paneMeetPrejoin(_ pane: WebPane) {
        let mic = Self.joinMicMuted, cam = Self.joinCameraOff
        guard mic || cam else { return }
        pane.webView.evaluateJavaScript("window.__gdeskPrejoin?.(\(mic), \(cam))")
    }

    func toggleMeetControl(_ kind: String) {
        let js = """
        (() => { const b = [...document.querySelectorAll('[data-is-muted]')].find(e =>
            new RegExp('\(kind)', 'i').test(e.getAttribute('aria-label') || ''));
          if (!b) return false; b.click(); return true; })()
        """
        panes[.meet]?.webView.evaluateJavaScript(js) { [weak self] result, _ in
            if (result as? Bool) != true { NSSound.beep() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.refreshMiniControls() }
        }
    }

    private func loadNextInQueue() {
        while let next = startupQueue.first {
            startupQueue.removeFirst()
            guard let pane = panes[next], !pane.isLoaded else { continue }
            pane.loadHome()
            DispatchQueue.main.asyncAfter(deadline: .now() + 12) { [weak self] in
                if self?.startupQueue.first != nil { self?.loadNextInQueue() }
            }
            return
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    private func buildUI() {
        guard let window else { return }

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false

        let sidebarView = NSView()
        sidebarView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: sidebarView.safeAreaLayoutGuide.topAnchor, constant: 8),
            stack.centerXAnchor.constraint(equalTo: sidebarView.centerXAnchor, constant: 4),
        ])
        let sidebarController = NSViewController()
        sidebarController.view = sidebarView

        let contentView = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.wantsLayer = true
        contentView.addSubview(container)
        NSLayoutConstraint.activate([
            container.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            container.topAnchor.constraint(equalTo: contentView.safeAreaLayoutGuide.topAnchor),
            container.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            contentView.widthAnchor.constraint(greaterThanOrEqualToConstant: 700),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: 500),
        ])
        let contentController = NSViewController()
        contentController.view = contentView

        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebarController)
        sidebarItem.minimumThickness = 88
        sidebarItem.maximumThickness = sidebarItem.minimumThickness
        sidebarItem.canCollapse = false
        let contentItem = NSSplitViewItem(viewController: contentController)

        let split = NSSplitViewController()
        split.addSplitViewItem(sidebarItem)
        split.addSplitViewItem(contentItem)
        window.contentViewController = split

        let toolbar = NSToolbar(identifier: "MainToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar

        for service in Service.allCases {
            let button = SidebarButton(service: service, target: self, action: #selector(sidebarClicked(_:)))
            stack.addArrangedSubview(button)
            buttons[service] = button

            let pane = WebPane(service: service)
            pane.router = self
            panes[service] = pane
            container.addSubview(pane.webView)
            pane.webView.pinEdges(to: container)
            pane.webView.isHidden = true
        }

        progressBar.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(progressBar)
        NSLayoutConstraint.activate([
            progressBar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            progressBar.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            progressBar.topAnchor.constraint(equalTo: container.topAnchor),
            progressBar.heightAnchor.constraint(equalToConstant: 2),
        ])
    }

    @objc private func sidebarClicked(_ sender: SidebarButton) {
        if sender.service == current, !(current == .meet && meetCall), let pane = panes[current] {
            pane.loadHome()
            return
        }
        select(sender.service)
    }

    func select(_ service: Service) {
        if current == .meet && service != .meet {
            if meetCall { moveMeetToMini() } else { releaseMeetIfIdle() }
        }
        if service == .meet && meetInMini && miniPanel.isDetached {
            miniPanel.makeKeyAndOrderFront(nil)
            return
        }
        if service == .meet { moveMeetBack() } else { lastNonMeet = service }
        window?.title = service.title
        if current != service { hiddenSince[current] = Date() }
        hiddenSince[service] = nil
        current = service
        updateAppearance()
        for (s, pane) in panes where !(s == .meet && meetInMini) { pane.webView.isHidden = s != service }
        for (s, button) in buttons { button.isActive = s == service }
        guard let pane = panes[service] else { return }
        pane.ensureLoaded()
        refreshZoomControl()
        window?.makeFirstResponder(pane.webView)
        observeProgress(of: pane)
    }

    func show(_ service: Service) {
        select(service)
        showWindow(nil)
        NSApp.activate()
    }

    func open(_ url: URL, in service: Service) {
        panes[service]?.load(url)
        show(service)
    }

    func openTarget(_ target: String?, in service: Service) {
        guard let target else { return show(service) }
        if service == .mail, let url = URL(string: target) { return open(url, in: .mail) }
        let wasLoaded = panes[service]?.isLoaded == true
        show(service)
        if service == .chat, wasLoaded { panes[.chat]?.openChatThread(target) }
    }

    private static func isDownload(_ url: URL) -> Bool {
        let host = url.host?.lowercased() ?? ""
        let query = url.query?.lowercased() ?? ""
        guard host.hasSuffix("usercontent.google.com") || host.hasSuffix("googleusercontent.com") else { return false }
        return url.path.contains("download") || query.contains("export=download") || query.contains("disp=attd")
    }

    private static let inCallJS = """
    !!document.querySelector('\(leaveButton), button[aria-label*="Leave call" i], button[aria-label*="hívás elhagyása" i]')
    """

    private static let stillInCallJS = """
    (window.__gdeskPCs || []).some((pc) => pc.connectionState === 'connected') || \(inCallJS)
    """

    private func releaseMeetIfIdle() {
        guard let pane = panes[.meet], pane.isLoaded,
              let url = pane.webView.url, url.path.count > 1, url.path != "/home", url.path != "/landing"
        else { return }
        pane.webView.evaluateJavaScript(Self.inCallJS) { result, _ in
            if (result as? Bool) != true { pane.loadHome() }
        }
    }

    func closeMeet() {
        panes[.meet]?.loadHome()
    }

    func reloadCurrent() { panes[current]?.webView.reload() }
    func zoom(_ direction: Int) {
        panes[current]?.stepZoom(direction)
        refreshZoomControl()
    }

    func applyZoomAll() { panes.values.forEach { $0.applyZoom() } }

    private func refreshZoomControl() {
        zoomControl?.setLabel("\(Int((currentZoom * 100).rounded()))%", forSegment: 1)
    }
    var currentZoom: CGFloat { panes[current]?.zoom ?? 1 }
    func goBack() { panes[current]?.goBack() }
    func goForward() { panes[current]?.webView.goForward() }

    // MARK: Toolbar

    private static let backItem = NSToolbarItem.Identifier("back")
    private static let forwardItem = NSToolbarItem.Identifier("forward")
    private static let reloadItem = NSToolbarItem.Identifier("reload")
    private static let closeDocItem = NSToolbarItem.Identifier("closeDocument")
    private static let zoomItem = NSToolbarItem.Identifier("zoom")
    private var zoomControl: NSSegmentedControl?

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.sidebarTrackingSeparator, Self.backItem, Self.forwardItem, Self.closeDocItem, .flexibleSpace, Self.zoomItem, Self.reloadItem]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        if id == Self.zoomItem {
            let control = NSSegmentedControl(images: [
                NSImage(systemSymbolName: "textformat.size.smaller", accessibilityDescription: L.zoomOut)!,
                NSImage(), NSImage(systemSymbolName: "textformat.size.larger", accessibilityDescription: L.zoomIn)!,
            ], trackingMode: .momentary, target: self, action: #selector(toolbarZoom(_:)))
            control.setImage(nil, forSegment: 1)
            control.setWidth(48, forSegment: 1)
            control.setToolTip(L.zoomOut + "  ⌘-", forSegment: 0)
            control.setToolTip(L.actualSize + "  ⌘0", forSegment: 1)
            control.setToolTip(L.zoomIn + "  ⌘+", forSegment: 2)
            zoomControl = control
            refreshZoomControl()
            let item = NSToolbarItem(itemIdentifier: id)
            item.view = control
            item.label = L.textSize
            return item
        }
        let spec: (String, String, Selector)
        switch id {
        case Self.backItem: spec = ("chevron.left", L.back, #selector(toolbarBack))
        case Self.forwardItem: spec = ("chevron.right", L.forward, #selector(toolbarForward))
        case Self.reloadItem: spec = ("arrow.clockwise", L.reload, #selector(toolbarReload))
        case Self.closeDocItem: spec = ("xmark", L.closeDocument, #selector(toolbarCloseDocument))
        default: return nil
        }
        let item = NSToolbarItem(itemIdentifier: id)
        item.image = NSImage(systemSymbolName: spec.0, accessibilityDescription: spec.1)
        item.label = spec.1
        item.toolTip = spec.1
        item.target = self
        item.action = spec.2
        item.isBordered = true
        return item
    }

    @objc private func toolbarBack() { goBack() }
    @objc private func toolbarForward() { goForward() }
    @objc private func toolbarReload() { reloadCurrent() }
    @objc private func toolbarCloseDocument() { panes[current]?.closeDocument() }

    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        let inDoc = panes[current]?.isInDocument ?? false
        if item.itemIdentifier == Self.backItem {
            window?.toolbar?.items.first { $0.itemIdentifier == Self.closeDocItem }?.isHidden = !inDoc
        }
        return item.itemIdentifier == Self.closeDocItem ? inDoc : true
    }
    @objc private func toolbarZoom(_ sender: NSSegmentedControl) { zoom([-1, 0, 1][sender.selectedSegment]) }

    // MARK: WebPaneRouter

    func route(_ url: URL, from pane: WebPane) {
        if Self.isDownload(url) { return pane.download(url) }
        if let owner = Service.owner(of: url) {
            open(url, in: owner)
        } else if GoogleHosts.staysInPane(url) {
            pane.load(url)
        } else {
            Browser.openExternal(url)
        }
    }

    func paneDidSignIn(_ pane: WebPane) {
        for other in panes.values where other !== pane && other.isLoaded && other.isOnSignInPage {
            other.loadHome()
        }
    }

    func paneDidFinishFirstLoad(_ pane: WebPane) {
        loadNextInQueue()
    }

    func pane(_ pane: WebPane, notifyTitle title: String, body: String, target: String?, icon: URL?) {
        if pane.service == .chat { lastChatNotify = Date() }
        WebPane.log.notice("notify \(pane.service.title, privacy: .public): \(title, privacy: .private)")
        onMessage?(pane.service, title, body, target, icon, false)
    }

    func pane(_ pane: WebPane, statusChanged label: String) {
        chatStatus = ChatStatus(label: label)
        onChatStatus?(chatStatus)
    }

    func pane(_ pane: WebPane, adoptCallPopup configuration: WKWebViewConfiguration) -> WKWebView? {
        guard let meet = panes[.meet], !meetCall, Date().timeIntervalSince(lastTransfer) > 30 else { return nil }
        lastTransfer = Date()
        let view = meet.adoptPopup(configuration)
        startupQueue.removeAll { $0 == .meet }
        select(.meet)
        return view
    }

    func paneMicrophoneChanged(_ pane: WebPane) {
        guard Date().timeIntervalSince(lastTransfer) > 30 else { return }
        let callPane = meetCall ? panes[.meet] : chatCall ? panes[.chat] : nil
        guard let call = callPane?.webView, call.microphoneCaptureState == .muted else { return }
        let stolen = panes.values.contains { $0.webView !== call && $0.webView.microphoneCaptureState == .active }
        guard stolen else { return }
        WebPane.log.notice("mic taken from call, restoring")
        for other in panes.values where other.webView !== call && other.webView.microphoneCaptureState == .active {
            other.webView.setMicrophoneCaptureState(.none)
        }
        call.setMicrophoneCaptureState(.active)
    }

    func pane(_ pane: WebPane, participant: MeetParticipant?) {
        guard let participant else { return participantCard.tileLeft() }
        guard meetCall else { return }
        let webView = pane.webView
        guard let window = webView.window, window.isVisible, !webView.isHidden else { return }
        let scale = webView.pageZoom * webView.magnification
        let r = participant.rect
        let y = webView.isFlipped ? r.minY * scale : webView.bounds.height - r.maxY * scale
        let local = NSRect(x: r.minX * scale, y: y, width: r.width * scale, height: r.height * scale)
        let tile = window.convertToScreen(webView.convert(local, to: nil))
        let attendees = attendeeLookup?(webView.url) ?? []
        let email = CalendarService.email(for: participant.name, in: attendees)
        WebPane.log.notice("participant \(participant.name, privacy: .private) email \(email ?? "-", privacy: .private) of \(attendees.count)")
        participantCard.present(id: participant.id, name: participant.name, email: email, avatar: participant.avatar,
                                near: tile, appearance: window.effectiveAppearance)
    }

    private static func encoded(_ email: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+?#")
        return email.addingPercentEncoding(withAllowedCharacters: allowed) ?? email
    }

    private func composeEmail(to email: String) {
        guard let mail = panes[.mail] else { return }
        let loaded = mail.isLoaded
        show(.mail)
        DispatchQueue.main.asyncAfter(deadline: .now() + (loaded ? 0.2 : 4)) { [weak self] in
            mail.webView.callAsyncJavaScript(Self.composeJS, arguments: ["email": email, "loaded": loaded],
                                             in: nil, in: .page) { result in
                let outcome = (try? result.get()) as? String ?? "error"
                WebPane.log.notice("compose \(outcome, privacy: .public)")
                guard let self else { return }
                if outcome == "ok" { return self.participantCard.dismiss() }
                ParticipantCard.copy(email)
                if self.participantCard.isVisible {
                    self.participantCard.showStatus(L.emailCopied)
                } else {
                    Notifier.shared.warning("\(L.emailCopied): \(email)")
                }
            }
        }
    }

    private static let composeJS = """
    const wait = (ms) => new Promise((r) => setTimeout(r, ms));
    const visible = (e) => !!e && e.getClientRects().length > 0;
    const until = async (fn, ms) => {
      for (let t = 0; t < ms; t += 150) { const v = fn(); if (v) return v; await wait(150); }
      return null;
    };
    const dialogs = () => [...document.querySelectorAll('[role="dialog"]')].filter((d) => visible(d) && d.querySelector('[name="subjectbox"]'));
    const before = new Set(dialogs());
    const button = await until(() => [...document.querySelectorAll('[gh="cm"]')].find(visible), loaded ? 4000 : 20000);
    if (!button) return 'nobutton';
    for (const type of ['mousedown', 'mouseup', 'click']) button.dispatchEvent(new MouseEvent(type, { bubbles: true, view: window }));
    const dialog = await until(() => dialogs().find((d) => !before.has(d)), 4000);
    if (!dialog) return 'nodialog';
    const input = await until(() => [...dialog.querySelectorAll('input:not([type="hidden"]):not([name="subjectbox"]), [role="combobox"][contenteditable="true"]')].find(visible), 3000);
    if (!input) return 'noinput';
    input.focus();
    document.execCommand('insertText', false, email);
    if (input.tagName === 'INPUT' && input.value !== email) {
      Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, email);
      input.dispatchEvent(new Event('input', { bubbles: true }));
    }
    await wait(300);
    const subject = dialog.querySelector('[name="subjectbox"]');
    if (subject) subject.focus();
    return 'ok';
    """

    private func scheduleMeeting(with email: String) {
        guard let url = URL(string: "https://calendar.google.com/calendar/r/eventedit?add=\(Self.encoded(email))") else { return }
        participantCard.dismiss()
        open(url, in: .calendar)
    }

    private static let startChatJS = """
    const wait = (ms) => new Promise((r) => setTimeout(r, ms));
    const visible = (e) => !!e && e.offsetParent !== null;
    const until = async (fn, ms) => {
      for (let t = 0; t < ms; t += 150) { const v = fn(); if (v) return v; await wait(150); }
      return null;
    };
    const labelOf = (e) => (e.getAttribute('aria-label') || e.innerText || '').trim();
    const find = (selector, re) => [...document.querySelectorAll(selector)].find((e) => visible(e) && re.test(labelOf(e)));
    const opener = await until(() => find('button[aria-label], [role="button"][aria-label]',
      /^(new chat|start a chat|új csevegés|csevegés indítása)/i), loaded ? 4000 : 15000);
    if (!opener) return 'noopener';
    opener.click();
    await wait(500);
    const item = find('[role="menuitem"]', /^(start a chat|find people|személyek keresése|csevegés indítása)/i);
    if (item) { item.click(); await wait(500); }
    const input = await until(() => {
      const a = document.activeElement;
      if (visible(a) && (a.tagName === 'INPUT' || a.isContentEditable)) return a;
      return [...document.querySelectorAll('input[role="combobox"], [role="combobox"] input, [role="dialog"] input[type="text"]')].find(visible);
    }, 3000);
    if (!input) return 'noinput';
    input.focus();
    document.execCommand('insertText', false, email);
    if (input.tagName === 'INPUT' && input.value !== email) {
      Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(input, email);
      input.dispatchEvent(new Event('input', { bubbles: true }));
    }
    const needle = email.toLowerCase();
    const option = await until(() => [...document.querySelectorAll('[role="option"]')]
      .find((o) => visible(o) && (o.innerText || '').toLowerCase().includes(needle)), 6000);
    if (!option) return 'nooption';
    option.click();
    const enter = { key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true };
    input.dispatchEvent(new KeyboardEvent('keydown', enter));
    input.dispatchEvent(new KeyboardEvent('keyup', enter));
    await wait(600);
    const start = find('[role="dialog"] button, [role="dialog"] [role="button"]', /^(start chat|chat|csevegés indítása|csevegés)$/i);
    if (start) start.click();
    const opened = await until(() => /\\/dm\\//.test(location.pathname) || location.hash.includes('/dm/'), 5000);
    return opened ? 'ok' : 'nodm';
    """

    private func startChat(with email: String) {
        guard let chat = panes[.chat] else { return }
        let loaded = chat.isLoaded
        show(.chat)
        DispatchQueue.main.asyncAfter(deadline: .now() + (loaded ? 0.2 : 4)) { [weak self] in
            self?.runStartChat(chat, email: email, loaded: loaded)
        }
    }

    private func runStartChat(_ chat: WebPane, email: String, loaded: Bool) {
        chat.webView.callAsyncJavaScript(Self.startChatJS, arguments: ["email": email, "loaded": loaded],
                                         in: nil, in: .page) { [weak self] result in
            let outcome = (try? result.get()) as? String ?? "error"
            WebPane.log.notice("start chat \(outcome, privacy: .public)")
            guard let self else { return }
            if outcome == "ok" { return self.participantCard.dismiss() }
            ParticipantCard.copy(email)
            if self.participantCard.isVisible {
                self.participantCard.showStatus(L.emailCopied)
            } else {
                Notifier.shared.warning("\(L.emailCopied): \(email)")
            }
        }
    }

    func paneDidReplaceWebView(_ pane: WebPane) {
        guard pane.service == current else { return }
        observeProgress(of: pane)
    }

    private func observeProgress(of pane: WebPane) {
        progressObservation = pane.webView.observe(\.estimatedProgress, options: [.initial, .new]) { [weak self] webView, _ in
            self?.progressBar.update(progress: webView.estimatedProgress, loading: webView.isLoading)
        }
    }

    var onRinging: ((Bool, String, URL?) -> Void)?

    func pane(_ pane: WebPane, ringing: Bool, caller: String, icon: URL?) {
        onRinging?(ringing, caller, icon)
    }

    func answerCall(_ accept: Bool) {
        panes[.chat]?.webView.evaluateJavaScript("window.postMessage('\(accept ? "gdesk-answer" : "gdesk-decline")', '*')")
    }

    func pane(_ pane: WebPane, callActive: Bool, frame: String) {
        guard callActive else {
            pendingCallFrames.remove(frame)
            chatCallFrames.remove(frame)
            chatCall = !chatCallFrames.isEmpty
            return setInCall(anyCall)
        }
        pendingCallFrames.insert(frame)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self, weak pane] in
            guard let self, let pane, self.pendingCallFrames.remove(frame) != nil else { return }
            self.confirmChatCall(frame, in: pane)
        }
    }

    private var pendingCallFrames = Set<String>()

    private func confirmChatCall(_ frame: String, in pane: WebPane) {
        chatCallFrames.insert(frame)
        chatCall = true
        if !meetCall, Date().timeIntervalSince(lastTransfer) > 60 {
            for delay in [2.0, 5, 9] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self, weak pane] in
                    guard let self, let pane, self.chatCall, !self.meetCall,
                          Date().timeIntervalSince(self.lastTransfer) > 60 else { return }
                    pane.webView.evaluateJavaScript("window.postMessage('gdesk-popout', '*')")
                }
            }
        }
        setInCall(anyCall)
    }

    func pane(_ pane: WebPane, unreadConversations: [(id: String, name: String)], meetings: [(id: String, name: String)]) {
        onChatUnreadList?(unreadConversations)
        let fresh = meetings.filter { !meetingUnread.contains($0.id) }
        meetingUnread = Set(meetings.map(\.id))
        updateMeetChatDot()
        for conversation in fresh {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                guard let self, self.meetingUnread.contains(conversation.id),
                      Date().timeIntervalSince(self.lastChatNotify) > 6 else { return }
                WebPane.log.notice("meeting chat unread without web notification, notifying")
                self.onMessage?(.chat, conversation.name, L.newChat, conversation.id, nil, false)
            }
        }
    }

    private var meetingUnread: Set<String> = []
    private var lastChatNotify = Date.distantPast

    private func updateMeetChatDot() {
        let show = inCall && !meetingUnread.isEmpty
        panes[.meet]?.webView.evaluateJavaScript(Self.meetChatDotJS(show)) { _, _ in }
    }

    private static func meetChatDotJS(_ show: Bool) -> String {
        """
        (() => {
          document.querySelectorAll('[data-gdesk-dot]').forEach((e) => e.remove());
          if (!\(show)) return;
          const buttons = [...document.querySelectorAll('button[aria-label]')].filter((b) => b.offsetParent !== null);
          const label = (b) => b.getAttribute('aria-label');
          const b = buttons.find((b) => /^(chat with everyone|csevegés mindenkivel)/i.test(label(b)))
            || buttons.find((b) => /\\bchat\\b|csevegés/i.test(label(b)));
          if (!b) return;
          if (getComputedStyle(b).position === 'static') b.style.position = 'relative';
          const dot = document.createElement('span');
          dot.setAttribute('data-gdesk-dot', '');
          dot.style.cssText = 'position:absolute;top:6px;right:6px;width:10px;height:10px;border-radius:50%;' +
            'background:#ea4335;box-shadow:0 0 0 2px #202124;pointer-events:none;z-index:10';
          b.appendChild(dot);
          b.addEventListener('click', () => dot.remove(), { once: true });
        })()
        """
    }

    struct Conversation {
        let id: String
        let name: String
        let avatar: URL?
        let isSpace: Bool
        let unread: Bool
        var isGroup: Bool { !isSpace && id.hasPrefix("space/") }
    }

    private static let conversationsJS = """
    (() => {
      const presence = /^(away|idle|active|do not disturb|offline|pinned conversation|meeting conversation|open in a pop-up|options|unread|press tab.*)$/i;
      const seen = new Map();
      document.querySelectorAll('[role="listitem"][data-group-id]').forEach((row) => {
        const id = row.getAttribute('data-group-id');
        if (seen.has(id)) return;
        const named = row.querySelector('[jsname="VYJYmb"]');
        const name = named ? named.innerText.split('\\n')[0].trim()
          : (row.innerText.split('\\n').map((s) => s.trim()).find((s) => s && !presence.test(s)) || '');
        if (!name) return;
        const img = row.querySelector('img');
        const section = row.closest('[data-section-type]');
        seen.set(id, [id, name, img ? img.src : '', section ? section.getAttribute('data-section-type') : '',
          row.getAttribute('data-is-unread') === 'true' ? '1' : '']);
      });
      return JSON.stringify([...seen.values()]);
    })()
    """

    func fetchConversations(_ completion: @escaping ([Conversation]) -> Void) {
        guard let chat = panes[.chat], chat.isLoaded else { return completion([]) }
        chat.webView.evaluateJavaScript(Self.conversationsJS) { result, _ in
            guard let text = result as? String, let data = text.data(using: .utf8),
                  let rows = try? JSONSerialization.jsonObject(with: data) as? [[String]] else { return completion([]) }
            completion(rows.compactMap { row in
                guard row.count == 5 else { return nil }
                return Conversation(id: row[0], name: row[1], avatar: URL(string: row[2]),
                                    isSpace: row[3] == "2" || (row[3].isEmpty && row[0].hasPrefix("space/")),
                                    unread: row[4] == "1")
            })
        }
    }

    private static let replyJS = """
    const wait = (ms) => new Promise((r) => setTimeout(r, ms));
    const id = target.split('/').pop();
    if (!location.pathname.includes('/' + id)) return 'wrong';
    const box = [...document.querySelectorAll('div[role="textbox"][contenteditable="true"]')].find((e) => e.offsetParent !== null);
    if (!box) return 'nobox';
    if ((box.innerText || '').trim()) return 'draft';
    box.focus();
    document.execCommand('insertText', false, text);
    await wait(200);
    if ((box.innerText || '').trim() !== text.trim()) return 'noinsert';
    const send = [...document.querySelectorAll('button[aria-label="Send message"]')].find((e) => e.offsetParent !== null);
    if (!send || send.disabled || send.getAttribute('aria-disabled') === 'true') return 'nosend';
    send.click();
    await wait(600);
    return (box.innerText || '').trim() ? 'notsent' : 'sent';
    """

    func reply(to target: String, text: String) {
        guard let chat = panes[.chat], chat.isLoaded else { return replyFailed(target) }
        chat.openChatThread(target)
        attemptReply(chat, target: target, text: text, attempt: 0)
    }

    private func attemptReply(_ chat: WebPane, target: String, text: String, attempt: Int) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            chat.webView.callAsyncJavaScript(Self.replyJS, arguments: ["target": target, "text": text],
                                              in: nil, in: .page) { result in
                let outcome = (try? result.get()) as? String ?? "error"
                WebPane.log.notice("reply \(target, privacy: .public) attempt \(attempt): \(outcome, privacy: .public)")
                switch outcome {
                case "sent": return
                case let pending where ["wrong", "nobox", "error"].contains(pending) && attempt < 20:
                    self?.attemptReply(chat, target: target, text: text, attempt: attempt + 1)
                default:
                    self?.replyFailed(target)
                }
            }
        }
    }

    private func replyFailed(_ target: String) {
        Notifier.shared.warning(L.replyFailed)
        openTarget(target, in: .chat)
    }

    var currentChatTarget: String? {
        guard let path = panes[.chat]?.webView.url?.path, let range = path.range(of: "/app/chat/") else { return nil }
        let id = path[range.upperBound...].split(separator: "/").first.map(String.init)
        return id.map { "chat/" + $0 }
    }

    func popOut(_ target: String, title: String? = nil) {
        guard let id = target.split(separator: "/").last.map(String.init) else { return }
        if let existing = popouts[id] { return existing.makeKeyAndOrderFront(nil) }
        let window = ChatPopout(conversationID: id, title: title ?? L.chat, zoom: panes[.chat]?.zoom ?? 1)
        WebPane.log.notice("popout \(id, privacy: .public)")
        window.onClose = { [weak self] in self?.popouts[id] = nil }
        popouts[id] = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private static let setStatusJS = """
    const button = document.querySelector('[role="button"][aria-label^="Status:"], [role="button"][aria-label^="Állapot:"]');
    if (!button) return false;
    const wait = (ms) => new Promise((r) => setTimeout(r, ms));
    const pick = async (pattern) => {
      const re = new RegExp(pattern, 'i');
      for (let i = 0; i < 12; i++) {
        const item = [...document.querySelectorAll('[role^="menuitem"]')]
          .find((e) => e.getBoundingClientRect().height > 0 && re.test(e.getAttribute('aria-label') || e.innerText || ''));
        if (item) { item.click(); return true; }
        await wait(150);
      }
      return false;
    };
    button.click();
    let ok = false;
    if (kind === 'active') ok = await pick('^(automatic|turn off|clear|automatikus)');
    else if (kind === 'away') ok = await pick('set as away|beállítás távollévőként');
    else ok = (await pick('^(do not disturb|ne zavarjanak)')) && (await pick(dnd));
    if (!ok) document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
    return ok;
    """

    func setChatStatus(_ status: ChatStatus, minutes: Int = 0) {
        guard let chat = panes[.chat], chat.isLoaded else { return }
        let kind = status == .active ? "active" : status == .away ? "away" : "dnd"
        let en = minutes < 60 ? "for \(minutes) minutes" : minutes == 60 ? "for 1 hour," : "for \(minutes / 60) hours"
        let hu = minutes < 60 ? "ennyi időre: \(minutes) perc," : "ennyi időre: \(minutes / 60) óra,"
        let dnd = "\(en)|\(hu)"
        chat.webView.callAsyncJavaScript(Self.setStatusJS, arguments: ["kind": kind, "dnd": dnd], in: nil, in: .page) { result in
            WebPane.log.notice("set status \(kind, privacy: .public) \(minutes) -> \(String(describing: try? result.get()), privacy: .public)")
        }
    }

    private func updateMailBadge() {
        var count = feedUnread
        if let mail = panes[.mail], mail.isLoaded, let title = mail.webView.title,
           title.hasPrefix("Inbox") || title.hasPrefix("Beérkező") {
            count = mail.unreadCount
        }
        guard buttons[.mail]?.badge != count else { return }
        buttons[.mail]?.badge = count
        onUnreadChange?(.mail, count)
    }

    func paneTitleChanged(_ pane: WebPane) {
        WebPane.log.notice("title \(pane.service.title, privacy: .public): \(pane.webView.title ?? "-", privacy: .private)")
        if pane.service == .mail && mailFeed.isHealthy {
            updateMailBadge()
            return mailFeed.refreshThrottled()
        }
        let count = pane.unreadCount
        buttons[pane.service]?.badge = count
        onUnreadChange?(pane.service, count)
    }
}

final class ProgressBar: NSView {
    private let fill = CALayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        fill.backgroundColor = NSColor.controlAccentColor.cgColor
        layer?.addSublayer(fill)
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(progress: Double, loading: Bool) {
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.2)
        fill.frame = CGRect(x: 0, y: 0, width: bounds.width * progress, height: bounds.height)
        fill.opacity = loading && progress < 1 ? 1 : 0
        CATransaction.commit()
    }
}

final class SidebarButton: NSButton {
    let service: Service
    private let badgeLabel = NSTextField(labelWithString: "")
    private var hovering = false { didSet { updateAppearance() } }

    var isActive = false { didSet { updateAppearance() } }
    var badge = 0 {
        didSet {
            badgeLabel.stringValue = badge > 99 ? "99+" : " \(badge) "
            badgeLabel.isHidden = badge == 0
        }
    }

    init(service: Service, target: AnyObject, action: Selector) {
        self.service = service
        super.init(frame: .zero)
        self.target = target
        self.action = action
        title = service.title
        imagePosition = .imageAbove
        imageScaling = .scaleNone
        isBordered = false
        font = .systemFont(ofSize: 10, weight: .medium)
        focusRingType = .none
        wantsLayer = true
        layer?.cornerRadius = 10
        toolTip = "\(service.title)  ⌘\(service.rawValue + 1)"
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 64),
            heightAnchor.constraint(equalToConstant: 54),
        ])

        badgeLabel.font = .monospacedDigitSystemFont(ofSize: 9, weight: .bold)
        badgeLabel.textColor = .white
        badgeLabel.alignment = .center
        badgeLabel.wantsLayer = true
        badgeLabel.drawsBackground = true
        badgeLabel.backgroundColor = .systemRed
        badgeLabel.layer?.cornerRadius = 7
        badgeLabel.layer?.masksToBounds = true
        badgeLabel.isHidden = true
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(badgeLabel)
        NSLayoutConstraint.activate([
            badgeLabel.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            badgeLabel.leadingAnchor.constraint(equalTo: centerXAnchor, constant: 6),
            badgeLabel.heightAnchor.constraint(equalToConstant: 14),
            badgeLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 14),
        ])

        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
        updateAppearance()
    }

    required init?(coder: NSCoder) { fatalError() }

    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }

    private func updateAppearance() {
        let name = isActive ? service.activeSymbol : service.symbol
        image = NSImage(systemSymbolName: name, accessibilityDescription: service.title)?
            .withSymbolConfiguration(.init(pointSize: 19, weight: isActive ? .semibold : .regular))
        contentTintColor = isActive ? .controlAccentColor : (hovering ? .labelColor : .secondaryLabelColor)
        let background: NSColor = isActive
            ? NSColor.controlAccentColor.withAlphaComponent(0.14)
            : (hovering ? NSColor.labelColor.withAlphaComponent(0.06) : .clear)
        layer?.backgroundColor = background.cgColor
    }
}
