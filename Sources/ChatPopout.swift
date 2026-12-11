import AppKit
import WebKit

final class ChatPopout: NSPanel, WKNavigationDelegate, WKUIDelegate {
    var onClose: (() -> Void)?
    private let webView: WKWebView
    private var titleObservation: NSKeyValueObservation?

    init(conversationID: String, title: String, zoom: CGFloat) {
        webView = DropWebView(frame: .zero, configuration: WebPane.makeConfiguration(for: .chat))
        let size = NSSize(width: 420, height: 620)
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(x: screen.maxX - size.width - 32, y: screen.maxY - size.height - 32)
        super.init(contentRect: NSRect(origin: origin, size: size),
                   styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                   backing: .buffered, defer: false)
        self.title = title
        titlebarAppearsTransparent = true
        isFloatingPanel = true
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        minSize = NSSize(width: 320, height: 360)
        setFrameAutosaveName("ChatPopout")

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.pageZoom = WebPane.textOnlyZoom ? 1 : zoom
        contentView = webView
        titleObservation = webView.observe(\.title, options: [.new]) { [weak self] webView, _ in
            guard let name = webView.title?.components(separatedBy: " - ").first, !name.isEmpty, name != "Chat" else { return }
            self?.title = name
        }
        webView.load(URLRequest(url: URL(string: "https://chat.google.com/u/0/app/chat/\(conversationID)")!))
    }

    func reloadAfterWake() {
        webView.reload()
    }

    override func close() {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        super.close()
        onClose?()
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url,
              navigationAction.targetFrame?.isMainFrame ?? true
        else { return decisionHandler(.allow) }
        if url.host == "chat.google.com" || GoogleHosts.staysInPane(url) { return decisionHandler(.allow) }
        decisionHandler(.cancel)
        NSApp.sendAction(#selector(AppDelegate.routeExternal(_:)), to: nil, from: url as NSURL)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url, url.scheme != "about" {
            NSApp.sendAction(#selector(AppDelegate.routeExternal(_:)), to: nil, from: url as NSURL)
        }
        return nil
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.beginSheetModal(for: self) { completionHandler($0 == .OK ? panel.urls : nil) }
    }
}
