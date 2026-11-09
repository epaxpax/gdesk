import Foundation
import WebKit

final class MailFeed: NSObject {
    struct Entry { let id: String; let author: String; let title: String; let link: String? }

    var onUpdate: ((Int, [Entry]) -> Void)?
    private(set) var isHealthy = false
    private(set) var hasFailed = false
    private var seen: Set<String> = []
    private var baseline = false
    private var timer: Timer?
    private var inFlight = false
    private var lastRefresh = Date.distantPast
    private var pendingRefresh = false
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        return URLSession(configuration: config)
    }()
    private static let url = URL(string: "https://mail.google.com/mail/u/0/feed/atom")!

    func start(interval: TimeInterval = 60) {
        timer = Timer.repeating(interval) { [weak self] in self?.refresh() }
        refresh()
    }

    func refreshThrottled() {
        let wait = 15 - Date().timeIntervalSince(lastRefresh)
        guard wait > 0 else { return refresh() }
        guard !pendingRefresh else { return }
        pendingRefresh = true
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            self?.pendingRefresh = false
            self?.refresh()
        }
    }

    func refresh() {
        guard !inFlight else { return }
        inFlight = true
        lastRefresh = Date()
        WKWebsiteDataStore.default().httpCookieStore.getAllCookies { [weak self] cookies in
            guard let self else { return }
            var request = URLRequest(url: Self.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
            let relevant = cookies.filter {
                let domain = $0.domain.hasPrefix(".") ? String($0.domain.dropFirst()) : $0.domain
                return domain == "mail.google.com" || domain == "google.com"
            }
            HTTPCookie.requestHeaderFields(with: relevant).forEach { request.setValue($1, forHTTPHeaderField: $0) }
            self.session.dataTask(with: request) { [weak self] data, response, _ in
                let status = (response as? HTTPURLResponse)?.statusCode ?? -1
                let parsed = status == 200 ? data.flatMap(FeedParser.parse) : nil
                DispatchQueue.main.async { self?.handle(parsed, status: status) }
            }.resume()
        }
    }

    private func handle(_ parsed: (Int, [Entry])?, status: Int) {
        inFlight = false
        guard let (count, entries) = parsed else {
            if isHealthy { WebPane.log.notice("mailfeed unhealthy status=\(status)") }
            isHealthy = false
            hasFailed = true
            return
        }
        isHealthy = true
        hasFailed = false
        let fresh = baseline ? entries.filter { !seen.contains($0.id) } : []
        seen = Set(entries.map(\.id))
        baseline = true
        WebPane.log.notice("mailfeed unread=\(count) new=\(fresh.count)")
        onUpdate?(count, fresh)
    }
}

private final class FeedParser: NSObject, XMLParserDelegate {
    private var count = 0
    private var entries: [MailFeed.Entry] = []
    private var path: [String] = []
    private var text = ""
    private var id = "", author = "", title = ""
    private var link: String?

    static func parse(_ data: Data) -> (Int, [MailFeed.Entry])? {
        let delegate = FeedParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse() else { return nil }
        return (delegate.count, delegate.entries)
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        path.append(name)
        text = ""
        if name == "entry" { id = ""; author = ""; title = ""; link = nil }
        if name == "link", path.contains("entry"), let href = attributes["href"] {
            link = href.replacingOccurrences(of: "http://", with: "https://")
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let inEntry = path.contains("entry")
        switch name {
        case "fullcount" where !inEntry: count = Int(value) ?? 0
        case "id" where inEntry: id = value
        case "title" where inEntry: title = value
        case "name" where inEntry && path.contains("author"): author = value
        case "entry": entries.append(.init(id: id, author: author, title: title, link: link))
        default: break
        }
        path.removeLast()
        text = ""
    }
}
