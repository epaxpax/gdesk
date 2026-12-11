import AppKit
import WebKit
import os

protocol WebPaneRouter: AnyObject {
    func route(_ url: URL, from pane: WebPane)
    func paneTitleChanged(_ pane: WebPane)
    func paneDidSignIn(_ pane: WebPane)
    func paneDidFinishFirstLoad(_ pane: WebPane)
    func pane(_ pane: WebPane, notifyTitle title: String, body: String, target: String?, icon: URL?)
    func pane(_ pane: WebPane, statusChanged label: String)
    func pane(_ pane: WebPane, unreadConversations: [(id: String, name: String)], meetings: [(id: String, name: String)])
    func pane(_ pane: WebPane, callActive: Bool, frame: String)
    func pane(_ pane: WebPane, ringing: Bool, caller: String, icon: URL?)
    func pane(_ pane: WebPane, adoptCallPopup configuration: WKWebViewConfiguration) -> WKWebView?
    func paneDidReplaceWebView(_ pane: WebPane)
    func paneMicrophoneChanged(_ pane: WebPane)
    func paneMeetPrejoin(_ pane: WebPane)
    func pane(_ pane: WebPane, participant: MeetParticipant?)
}

struct MeetParticipant {
    let id: String
    let name: String
    let avatar: URL?
    let rect: CGRect
}

final class WebPane: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, WKDownloadDelegate {
    let service: Service
    private(set) var webView: WKWebView
    private let configuration: WKWebViewConfiguration
    private var isAdopted = false
    weak var router: WebPaneRouter?

    private var titleObservation: NSKeyValueObservation?
    private var micObservation: NSKeyValueObservation?
    private var popupCatchers = Set<PopupCatcher>()
    private(set) var isLoaded = false
    private(set) var loadedAt = Date.distantPast
    var baselineMB: Int?
    private var didFinishFirstLoad = false
    private var fileViewers = 0
    private var crashes: [Date] = []
    private var downloads: [ObjectIdentifier: URL] = [:]

    static let zoomSteps: [CGFloat] = [0.67, 0.75, 0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2]

    var zoom: CGFloat {
        get {
            let v = UserDefaults.standard.double(forKey: "zoom.\(service.rawValue)")
            return v > 0 ? v : 1
        }
        set {
            UserDefaults.standard.set(Double(newValue), forKey: "zoom.\(service.rawValue)")
            applyZoom()
        }
    }

    static var textOnlyZoom: Bool {
        get { UserDefaults.standard.object(forKey: "zoomTextOnly") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "zoomTextOnly") }
    }

    func applyZoom() {
        let selector = NSSelectorFromString("_setTextZoomFactor:")
        let canTextZoom = webView.responds(to: selector)
        let textOnly = Self.textOnlyZoom && canTextZoom && fileViewers == 0
        webView.pageZoom = textOnly ? 1 : zoom
        guard canTextZoom else { return }
        typealias Setter = @convention(c) (AnyObject, Selector, Double) -> Void
        unsafeBitCast(webView.method(for: selector), to: Setter.self)(webView, selector, textOnly ? zoom : 1)
    }

    func stepZoom(_ direction: Int) {
        let steps = Self.zoomSteps
        if direction == 0 { zoom = 1; return }
        let next = direction > 0 ? steps.first { $0 > zoom + 0.001 } : steps.last { $0 < zoom - 0.001 }
        if let next { zoom = next }
    }

    init(service: Service) {
        self.service = service
        let config = WebPane.makeConfiguration(for: service)
        configuration = config
        webView = DropWebView(frame: .zero, configuration: config)
        super.init()
        config.userContentController.addUserScript(
            WKUserScript(source: Self.notificationShim, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        config.userContentController.add(WeakScriptHandler(self), name: "gdeskNotify")
        config.userContentController.add(WeakScriptHandler(self), name: "gdeskWatch")
        config.userContentController.addUserScript(
            WKUserScript(source: Watchers.fileViewer, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        if service == .meet {
            config.userContentController.addUserScript(
                WKUserScript(source: Watchers.rtcHook, injectionTime: .atDocumentStart, forMainFrameOnly: true))
            config.userContentController.addUserScript(
                WKUserScript(source: Watchers.frameHello, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
            config.userContentController.addUserScript(
                WKUserScript(source: Watchers.prejoin, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
            config.userContentController.addUserScript(
                WKUserScript(source: Watchers.participantHover, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        if service == .chat {
            config.userContentController.addUserScript(
                WKUserScript(source: Watchers.callHook, injectionTime: .atDocumentStart, forMainFrameOnly: false))
            config.userContentController.addUserScript(
                WKUserScript(source: Watchers.chat, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
            config.userContentController.addUserScript(
                WKUserScript(source: Watchers.chatStyle, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
            config.userContentController.addUserScript(
                WKUserScript(source: Watchers.stickToBottom, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        }
        setUp(webView)
    }

    private func setUp(_ view: WKWebView) {
        view.navigationDelegate = self
        view.uiDelegate = self
        view.allowsBackForwardNavigationGestures = true
        view.allowsMagnification = true
        view.translatesAutoresizingMaskIntoConstraints = false
        view.isInspectable = true
        (view as? DropWebView)?.dropsToComposer = service == .chat || service == .meet
        if service == .meet { Self.setPrivate(view, "windowOcclusionDetectionEnabled", false) }
        titleObservation = view.observe(\.title, options: [.new]) { [weak self] _, _ in
            guard let self else { return }
            self.router?.paneTitleChanged(self)
        }
        micObservation = view.observe(\.microphoneCaptureState, options: [.old, .new]) { [weak self] view, change in
            guard let self, change.oldValue != change.newValue else { return }
            Self.log.notice("mic \(self.service.title, privacy: .public) \(view.microphoneCaptureState.rawValue)")
            self.router?.paneMicrophoneChanged(self)
        }
        webView = view
        applyZoom()
    }

    private func replaceWebView(with view: WKWebView) {
        let old = webView
        old.stopLoading()
        old.navigationDelegate = nil
        old.uiDelegate = nil
        setUp(view)
        view.isHidden = old.isHidden
        if let parent = old.superview {
            parent.addSubview(view, positioned: .below, relativeTo: old)
            view.pinEdges(to: parent)
        }
        old.removeFromSuperview()
        router?.paneDidReplaceWebView(self)
    }

    func adoptPopup(_ popupConfiguration: WKWebViewConfiguration) -> WKWebView {
        Self.log.notice("adopt popup \(self.service.title, privacy: .public)")
        popupConfiguration.userContentController = configuration.userContentController
        popupConfiguration.preferences = configuration.preferences
        popupConfiguration.applicationNameForUserAgent = configuration.applicationNameForUserAgent
        let view = DropWebView(frame: .zero, configuration: popupConfiguration)
        replaceWebView(with: view)
        isAdopted = true
        isLoaded = true
        loadedAt = Date()
        return view
    }

    static let log = Logger(subsystem: "hu.falcsik.gdesk", category: "web")

    func loadHome() {
        load(service.homeURL)
    }

    func load(_ url: URL) {
        Self.log.notice("load \(self.service.title, privacy: .public)")
        isLoaded = true
        loadedAt = Date()
        baselineMB = nil
        webView.load(URLRequest(url: url))
    }

    func reloadAfterWake() {
        guard webView.url != nil, !isAdopted else { return loadHome() }
        loadedAt = Date()
        baselineMB = nil
        webView.reload()
    }

    func hibernate() {
        Self.log.notice("hibernate \(self.service.title, privacy: .public)")
        isLoaded = false
        baselineMB = nil
        if isAdopted {
            isAdopted = false
            replaceWebView(with: DropWebView(frame: .zero, configuration: configuration))
            return
        }
        let kill = NSSelectorFromString("_killWebContentProcessAndResetState")
        if webView.responds(to: kill) {
            webView.perform(kill)
        } else {
            webView.load(URLRequest(url: URL(string: "about:blank")!))
        }
    }

    var processFootprintMB: Int? {
        let selector = NSSelectorFromString("_webProcessIdentifier")
        guard webView.responds(to: selector) else { return nil }
        typealias Getter = @convention(c) (AnyObject, Selector) -> Int32
        let pid = unsafeBitCast(webView.method(for: selector), to: Getter.self)(webView, selector)
        guard pid > 0 else { return nil }
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) }
        }
        return result == 0 ? Int(info.ri_phys_footprint / 1_048_576) : nil
    }

    private static let draftJS = """
    (() => {
      const docs = [document];
      document.querySelectorAll('iframe').forEach((f) => { try { if (f.contentDocument) docs.push(f.contentDocument); } catch (e) {} });
      const typed = docs.some((d) => [...d.querySelectorAll('[contenteditable="true"], textarea')]
        .some((e) => e.offsetParent !== null && (e.innerText || e.value || '').trim().length > 0));
      const busy = location.host === 'drive.google.com'
        && [...document.querySelectorAll('[role="progressbar"]')].some((e) => e.offsetParent !== null);
      return typed || busy;
    })()
    """

    func hasUnsavedWork(_ completion: @escaping (Bool) -> Void) {
        guard isLoaded else { return completion(false) }
        webView.evaluateJavaScript(Self.draftJS) { result, _ in completion((result as? Bool) == true) }
    }

    func openChatThread(_ groupID: String) {
        let js = """
        const row = document.querySelector(`[role="listitem"][data-group-id="${CSS.escape(id)}"]`);
        if (!row) return false;
        (row.querySelector('[role="link"], a, [role="button"]') || row).click();
        return true;
        """
        webView.callAsyncJavaScript(js, arguments: ["id": groupID], in: nil, in: .page) { [weak self] result in
            if case .success(let value) = result, (value as? Bool) == true { return }
            Self.log.notice("chat thread not in sidebar, loading: \(groupID, privacy: .public)")
            guard let id = groupID.split(separator: "/").last,
                  let url = URL(string: "https://chat.google.com/u/0/app/chat/\(id)") else { return }
            self?.load(url)
        }
    }

    func download(_ url: URL) {
        webView.startDownload(using: URLRequest(url: url)) { [weak self] in $0.delegate = self }
    }

    func ensureLoaded() {
        if !isLoaded { loadHome() }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let origin = message.frameInfo.securityOrigin
        guard origin.protocol == "https", GoogleHosts.isTrusted(origin.host),
              let dict = message.body as? [String: Any] else { return }
        guard message.name == "gdeskWatch" else {
            let title = dict["title"] as? String ?? ""
            let body = dict["body"] as? String ?? ""
            let target = dict["target"] as? String ?? ""
            Self.log.notice("web-notification \(self.service.title, privacy: .public): \(title, privacy: .private) target=\(target, privacy: .public)")
            guard service == .chat, !title.isEmpty || !body.isEmpty else { return }
            let icon = (dict["icon"] as? String).flatMap(URL.init(string:))
            router?.pane(self, notifyTitle: title, body: body, target: target.isEmpty ? nil : target, icon: icon)
            return
        }
        switch dict["type"] as? String {
        case "unread":
            externalUnread = dict["count"] as? Int
            Self.log.notice("watch-unread \(self.service.title, privacy: .public): \(self.externalUnread ?? -1)")
            router?.paneTitleChanged(self)
        case "unreadList":
            let rows = (dict["items"] as? [[String]] ?? []).filter { $0.count >= 2 }
            let items = rows.map { (id: $0[0], name: $0[1]) }
            let meetings = rows.filter { $0.count > 2 && $0[2] == "1" }.map { (id: $0[0], name: $0[1]) }
            Self.log.notice("watch-unreadlist \(items.map(\.name).joined(separator: ", "), privacy: .private) meetings=\(meetings.count)")
            router?.pane(self, unreadConversations: items, meetings: meetings)
        case "status":
            let label = dict["value"] as? String ?? ""
            Self.log.notice("watch-status \(label, privacy: .public)")
            router?.pane(self, statusChanged: label)
        case "call":
            let active = dict["active"] as? Bool ?? false
            Self.log.notice("watch-call \(self.service.title, privacy: .public): \(active)")
            router?.pane(self, callActive: active, frame: dict["frame"] as? String ?? "")
        case "ring":
            let active = dict["active"] as? Bool ?? false
            Self.log.notice("watch-ring \(active) \(dict["text"] as? String ?? "", privacy: .private)")
            let icon = (dict["icon"] as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }
            router?.pane(self, ringing: active, caller: dict["caller"] as? String ?? "", icon: icon)
        case "fileviewer":
            let open = dict["open"] as? Bool ?? false
            fileViewers = max(0, fileViewers + (open ? 1 : -1))
            Self.log.notice("fileviewer \(self.service.title, privacy: .public) \(origin.host, privacy: .public) open=\(open) count=\(self.fileViewers)")
            applyZoom()
        case "frame":
            (webView as? DropWebView)?.addFrame(message.frameInfo)
        case "prejoin":
            Self.log.notice("meet prejoin")
            router?.paneMeetPrejoin(self)
        case "participant":
            guard service == .meet else { return }
            guard let id = dict["id"] as? String, !id.isEmpty, let name = dict["name"] as? String,
                  let r = dict["rect"] as? [String: Any] else {
                router?.pane(self, participant: nil)
                return
            }
            let n = { (key: String) in CGFloat((r[key] as? NSNumber)?.doubleValue ?? 0) }
            let avatar = (dict["avatar"] as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }
            Self.log.notice("participant hover \(name, privacy: .private)")
            router?.pane(self, participant: MeetParticipant(id: id, name: name, avatar: avatar,
                                                            rect: CGRect(x: n("x"), y: n("y"), width: n("w"), height: n("h"))))
        case "popout":
            Self.log.notice("call transfer \(dict["result"] as? String ?? "-", privacy: .public)")
        default:
            break
        }
    }

    private static let notificationShim = """
    (() => {
      const findTarget = (data) => {
        let parsed = data;
        try { if (typeof data === 'string') parsed = JSON.parse(data); } catch (e) {}
        const strings = [];
        const walk = (v) => {
          if (typeof v === 'string') strings.push(v);
          else if (Array.isArray(v)) v.forEach(walk);
          else if (v && typeof v === 'object') Object.values(v).forEach(walk);
        };
        walk(parsed);
        let doc = document;
        try { doc = window.top.document; } catch (e) {}
        for (const s of strings) {
          for (const kind of ['dm', 'space']) {
            try { if (doc.querySelector(`[data-group-id="${CSS.escape(kind + '/' + s)}"]`)) return kind + '/' + s; } catch (e) {}
          }
        }
        return '';
      };
      const post = (title, options) => {
        try {
          let icon = '';
          try { if (options && options.icon) icon = new URL(options.icon, location.href).href; } catch (e) {}
          const body = String((options && options.body) || '');
          const target = findTarget(options && options.data);
          window.webkit.messageHandlers.gdeskNotify.postMessage({
            title: String(title || ''), body, icon, target
          });
        } catch (e) {}
      };
      class GDeskNotification extends EventTarget {
        constructor(title, options) {
          super();
          this.title = title; this.body = options && options.body; this.tag = options && options.tag;
          this.onclick = null; this.onclose = null; this.onshow = null; this.onerror = null;
          post(title, options);
        }
        close() {}
        static get permission() { return 'granted'; }
        static requestPermission(cb) { if (cb) cb('granted'); return Promise.resolve('granted'); }
      }
      GDeskNotification.maxActions = 0;
      window.Notification = GDeskNotification;
      if (window.ServiceWorkerRegistration) {
        ServiceWorkerRegistration.prototype.showNotification = function (title, options) {
          post(title, options); return Promise.resolve();
        };
      }
      if (navigator.permissions && navigator.permissions.query) {
        const query = navigator.permissions.query.bind(navigator.permissions);
        navigator.permissions.query = (desc) =>
          desc && desc.name === 'notifications'
            ? Promise.resolve({ state: 'granted', status: 'granted', onchange: null,
                addEventListener() {}, removeEventListener() {} })
            : query(desc);
      }
    })();
    """

    private var externalUnread: Int?

    var unreadCount: Int {
        if let externalUnread { return externalUnread }
        guard let title = webView.title,
              let open = title.firstIndex(of: "("),
              let close = title[open...].firstIndex(of: ")")
        else { return 0 }
        return Int(title[title.index(after: open)..<close]) ?? 0
    }

    private static func setPrivate(_ object: NSObject, _ key: String, _ value: Bool) {
        let setter = NSSelectorFromString("_set" + key.prefix(1).uppercased() + key.dropFirst() + ":")
        if object.responds(to: setter) { object.setValue(value, forKey: key) }
    }

    static func makeConfiguration(for service: Service) -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.applicationNameForUserAgent = "Version/\(safariVersion) Safari/605.1.15"
        config.mediaTypesRequiringUserActionForPlayback = []
        let prefs = config.preferences
        prefs.javaScriptCanOpenWindowsAutomatically = true
        prefs.isElementFullscreenEnabled = true
        for key in ["screenCaptureEnabled", "mediaDevicesEnabled"] {
            setPrivate(prefs, key, true)
        }
        prefs.inactiveSchedulingPolicy = service == .chat || service == .meet ? .none : .suspend
        if service == .meet || service == .chat {
            for key in ["hiddenPageDOMTimerThrottlingEnabled", "hiddenPageDOMTimerThrottlingAutoIncreases",
                        "pageVisibilityBasedProcessSuppressionEnabled"] {
                setPrivate(prefs, key, false)
            }
        }
        return config
    }

    private static let safariVersion: String = {
        let plist = URL(fileURLWithPath: "/Applications/Safari.app/Contents/Info.plist")
        if let dict = NSDictionary(contentsOf: plist),
           let version = dict["CFBundleShortVersionString"] as? String {
            return version
        }
        return "18.0"
    }()

    // MARK: Navigation

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if navigationAction.shouldPerformDownload { return decisionHandler(.download) }
        if navigationAction.request.url?.isFileURL == true { return decisionHandler(.cancel) }
        guard let url = navigationAction.request.url,
              navigationAction.targetFrame?.isMainFrame ?? true,
              navigationAction.navigationType == .linkActivated
        else { return decisionHandler(.allow) }

        let target = GoogleHosts.unwrapRedirect(url)
        if let owner = Service.owner(of: target), owner != service {
            decisionHandler(.cancel)
            router?.route(target, from: self)
        } else if !GoogleHosts.isInternal(target) {
            decisionHandler(.cancel)
            router?.route(target, from: self)
        } else {
            decisionHandler(.allow)
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        let disposition = (navigationResponse.response as? HTTPURLResponse)?
            .value(forHTTPHeaderField: "Content-Disposition")?.lowercased() ?? ""
        let isDownload = !navigationResponse.canShowMIMEType || disposition.hasPrefix("attachment")
        decisionHandler(isDownload ? .download : .allow)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    // MARK: Downloads

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        let name = (suggestedFilename as NSString).lastPathComponent
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var destination = folder.appendingPathComponent(name)
        var index = 1
        while FileManager.default.fileExists(atPath: destination.path) {
            index += 1
            destination = folder.appendingPathComponent(ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)")
        }
        downloads[ObjectIdentifier(download)] = destination
        Self.log.notice("download start \(destination.lastPathComponent, privacy: .private)")
        completionHandler(destination)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let file = downloads.removeValue(forKey: ObjectIdentifier(download)) else { return }
        DistributedNotificationCenter.default().post(name: .init("com.apple.DownloadFileFinished"), object: file.path)
        Self.log.notice("download done \(file.lastPathComponent, privacy: .private) from \(download.originalRequest?.url?.path ?? "-", privacy: .public)")
        if service == .chat {
            FilePreview.shared.show(file)
        } else {
            Notifier.shared.downloaded(file)
        }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let file = downloads.removeValue(forKey: ObjectIdentifier(download))
        Self.log.notice("download failed \(file?.lastPathComponent ?? "-", privacy: .private): \(error.localizedDescription, privacy: .public)")
        Notifier.shared.downloadFailed(file?.lastPathComponent ?? "")
    }

    // MARK: Popups

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        Self.log.notice("popup \(self.service.title, privacy: .public) url=\((navigationAction.request.url?.host ?? "-") + (navigationAction.request.url?.path ?? ""), privacy: .public) w=\(windowFeatures.width?.intValue ?? -1) h=\(windowFeatures.height?.intValue ?? -1)")
        if service == .chat, let url = navigationAction.request.url,
           url.host == "meet.google.com", url.path.hasPrefix("/~transfer") {
            return router?.pane(self, adoptCallPopup: configuration)
        }
        if let url = navigationAction.request.url, url.scheme != "about" {
            router?.route(GoogleHosts.unwrapRedirect(url), from: self)
            return nil
        }
        let catcher = PopupCatcher(configuration: configuration) { [weak self] catcher, url in
            guard let self else { return }
            self.popupCatchers.remove(catcher)
            self.router?.route(GoogleHosts.unwrapRedirect(url), from: self)
        }
        popupCatchers.insert(catcher)
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self, weak catcher] in
            guard let self, let catcher, self.popupCatchers.contains(catcher) else { return }
            self.popupCatchers.remove(catcher)
            catcher.webView.navigationDelegate = nil
        }
        return catcher.webView
    }

    var isOnSignInPage: Bool {
        guard let url = webView.url else { return true }
        return GoogleHosts.isSignIn(url)
    }

    private var wasOnSignInPage = false

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        fileViewers = 0
        applyZoom()
        Self.log.notice("commit \(self.service.title, privacy: .public)")
        if !didFinishFirstLoad {
            didFinishFirstLoad = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                guard let self else { return }
                self.router?.paneDidFinishFirstLoad(self)
            }
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Self.log.notice("finish \(self.service.title, privacy: .public)")
        let onSignIn = isOnSignInPage
        if wasOnSignInPage && !onSignIn {
            router?.paneDidSignIn(self)
        }
        wasOnSignInPage = onSignIn
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard isLoaded, webView === self.webView else { return }
        let now = Date()
        crashes = crashes.filter { now.timeIntervalSince($0) < 600 } + [now]
        let delay = min(300, 5 * pow(2, Double(crashes.count - 1)))
        Self.log.notice("crash \(self.service.title, privacy: .public) #\(self.crashes.count), reload in \(Int(delay))s")
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.isLoaded else { return }
            if self.webView.url == nil { self.loadHome() } else { self.webView.reload() }
        }
    }

    // MARK: Media

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(GoogleHosts.mediaHosts.contains(origin.host.lowercased()) ? .grant : .prompt)
    }

    @objc(_webView:requestDisplayCapturePermissionForOrigin:initiatedByFrame:withSystemAudio:decisionHandler:)
    func _webView(_ webView: WKWebView, requestDisplayCapturePermissionFor origin: WKSecurityOrigin,
                  initiatedByFrame frame: WKFrameInfo, withSystemAudio: Bool,
                  decisionHandler: @escaping (Int) -> Void) {
        decisionHandler(origin.host.lowercased() == "meet.google.com" ? 1 : 0)
    }

    var isInDocument: Bool { webView.url.flatMap(Self.documentKey) != nil }

    func goBack() {
        guard let target = documentExit() else { webView.goBack(); return }
        webView.go(to: target)
    }

    func closeDocument() {
        guard isInDocument else { return }
        if let target = documentExit() { webView.go(to: target) } else { loadHome() }
    }

    private func documentExit() -> WKBackForwardListItem? {
        guard let doc = webView.url.flatMap(Self.documentKey) else { return nil }
        return webView.backForwardList.backList.last { Self.documentKey($0.url) != doc }
    }

    private static func documentKey(_ url: URL) -> String? {
        guard url.host == "docs.google.com" else { return nil }
        let parts = url.pathComponents
        guard let i = parts.firstIndex(of: "d"), i + 1 < parts.count else { return nil }
        return parts[i + 1]
    }

    // MARK: Dialogs

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = message
        alert.runModal()
        completionHandler()
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = NSAlert()
        alert.messageText = message
        alert.addButton(withTitle: L.alertOK)
        alert.addButton(withTitle: L.cancel)
        completionHandler(alert.runModal() == .alertFirstButtonReturn)
    }

    @objc(_webView:runBeforeUnloadConfirmPanelWithMessage:initiatedByFrame:completionHandler:)
    func webView(_ webView: WKWebView, runBeforeUnloadConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = NSAlert()
        alert.messageText = L.leavePage
        alert.informativeText = L.leavePageInfo
        alert.addButton(withTitle: L.leave)
        alert.addButton(withTitle: L.stay)
        completionHandler(alert.runModal() == .alertFirstButtonReturn)
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.begin { completionHandler($0 == .OK ? panel.urls : nil) }
    }
}

private final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?

    init(_ target: WKScriptMessageHandler) { self.target = target }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}

private final class PopupCatcher: NSObject, WKNavigationDelegate {
    let webView: WKWebView
    private let onURL: (PopupCatcher, URL) -> Void

    init(configuration: WKWebViewConfiguration, onURL: @escaping (PopupCatcher, URL) -> Void) {
        webView = WKWebView(frame: .zero, configuration: configuration)
        self.onURL = onURL
        super.init()
        webView.navigationDelegate = self
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url, url.scheme != "about" else {
            return decisionHandler(.allow)
        }
        decisionHandler(.cancel)
        onURL(self, url)
    }
}
