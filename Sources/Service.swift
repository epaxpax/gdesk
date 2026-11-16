import Foundation

enum Service: Int, CaseIterable {
    case calendar, mail, chat, meet, drive

    var title: String {
        switch self {
        case .calendar: return L.calendar
        case .mail: return L.mail
        case .chat: return L.chat
        case .meet: return L.meet
        case .drive: return L.drive
        }
    }

    var symbol: String {
        switch self {
        case .calendar: return "calendar"
        case .mail: return "envelope"
        case .chat: return "bubble.left.and.bubble.right"
        case .meet: return "video"
        case .drive: return "folder"
        }
    }

    var activeSymbol: String {
        switch self {
        case .calendar: return "calendar"
        default: return symbol + ".fill"
        }
    }

    var homeURL: URL {
        switch self {
        case .calendar: return URL(string: "https://calendar.google.com/calendar/u/0/r")!
        case .mail: return URL(string: "https://mail.google.com/mail/u/0/")!
        case .chat: return URL(string: "https://chat.google.com/u/0/")!
        case .meet: return URL(string: "https://meet.google.com/")!
        case .drive: return URL(string: "https://drive.google.com/drive/u/0/")!
        }
    }

    static func owner(of url: URL) -> Service? {
        guard let host = url.host?.lowercased() else { return nil }
        switch host {
        case "meet.google.com": return .meet
        case "calendar.google.com": return .calendar
        case "chat.google.com": return .chat
        case "mail.google.com": return url.path.hasPrefix("/chat") ? .chat : .mail
        case "drive.google.com", "docs.google.com": return .drive
        default: return nil
        }
    }
}

enum GoogleHosts {
    private static let suffixes = [
        "google.com", "googleusercontent.com", "gstatic.com", "googleapis.com",
        "google.hu", "youtube.com", "ytimg.com", "googlevideo.com",
    ]

    private static let inPaneHosts: Set<String> = [
        "accounts.google.com", "workspace.google.com", "myaccount.google.com",
        "accounts.youtube.com", "www.google.com",
    ]

    static func staysInPane(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return inPaneHosts.contains(host)
    }

    static func isSignIn(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == "accounts.google.com" || host == "accounts.youtube.com"
    }

    static func isInternal(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return true }
        return suffixes.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    static func unwrapRedirect(_ url: URL) -> URL {
        guard let host = url.host?.lowercased(),
              host == "www.google.com" || host == "google.com",
              url.path == "/url",
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let target = comps.queryItems?.first(where: { $0.name == "q" || $0.name == "url" })?.value,
              let targetURL = URL(string: target),
              Browser.isWeb(targetURL)
        else { return url }
        return targetURL
    }

    static let mediaHosts: Set = ["meet.google.com", "chat.google.com", "mail.google.com"]

    static func isTrusted(_ host: String) -> Bool {
        let host = host.lowercased()
        return host == "google.com" || host.hasSuffix(".google.com")
    }
}

extension Timer {
    @discardableResult
    static func repeating(_ interval: TimeInterval, _ block: @escaping () -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true) { _ in block() }
        timer.tolerance = interval * 0.2
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}
