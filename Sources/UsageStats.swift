import AppKit
import EventKit
import UserNotifications
import os

enum UsagePing {
    static let endpoint = URL(string: "https://gdesk.goatcounter.com/count")!

    static func path(appVersion: String, macOS: OperatingSystemVersion) -> String {
        "app/\(safe(appVersion))/macos-\(macOS.majorVersion).\(macOS.minorVersion)"
    }

    static func url(endpoint: URL = endpoint, path: String) -> URL {
        var c = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        c.queryItems = [URLQueryItem(name: "p", value: path),
                        URLQueryItem(name: "t", value: "GDesk"),
                        URLQueryItem(name: "e", value: "true"),
                        URLQueryItem(name: "rnd", value: String(Int.random(in: 100_000...999_999)))]
        return c.url!
    }

    static func userAgent(appVersion: String, macOS: OperatingSystemVersion) -> String {
        "GDesk/\(safe(appVersion)) (Macintosh; macOS \(macOS.majorVersion).\(macOS.minorVersion))"
    }

    static func isDue(lastPing: Date?, now: Date, calendar: Calendar = .current) -> Bool {
        guard let lastPing else { return true }
        return !calendar.isDate(lastPing, inSameDayAs: now)
    }

    private static func safe(_ s: String) -> String {
        let kept = s.filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" }
        return kept.isEmpty ? "unknown" : kept
    }
}

enum UsageStats {
    private static let enabledKey = "usageStatsEnabled"
    private static let askedKey = "usageStatsAsked"
    private static let lastPingKey = "usageStatsLastPing"
    private static let endpointOverrideKey = "usagePingURL"
    private static let log = Logger(subsystem: "hu.falcsik.gdesk", category: "stats")
    private static var sending = false
    private static var timer: Timer?

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: enabledKey)
            if newValue { pingIfDue() }
        }
    }

    static func start(canAsk: @escaping () -> Bool) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { pingIfDue() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { askIfNeeded(canAsk: canAsk) }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification,
                                                          object: nil, queue: .main) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 60) { pingIfDue() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in pingIfDue() }
    }

    private static func askIfNeeded(canAsk: @escaping () -> Bool) {
        guard !UserDefaults.standard.bool(forKey: askedKey) else { return }
        permissionsSettled { settled in
            guard settled, canAsk(), NSApp.modalWindow == nil, NSApp.keyWindow?.attachedSheet == nil else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 60) { askIfNeeded(canAsk: canAsk) }
                return
            }
            let alert = NSAlert()
            alert.messageText = L.statsPromptTitle
            alert.informativeText = L.statsPromptBody
            alert.addButton(withTitle: L.statsSend)
            alert.addButton(withTitle: L.statsDecline)
            NSApp.activate()
            let accepted = alert.runModal() == .alertFirstButtonReturn
            UserDefaults.standard.set(true, forKey: askedKey)
            isEnabled = accepted
        }
    }

    private static func permissionsSettled(_ done: @escaping (Bool) -> Void) {
        guard EKEventStore.authorizationStatus(for: .event) != .notDetermined else { return done(false) }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let settled = settings.authorizationStatus != .notDetermined
            DispatchQueue.main.async { done(settled) }
        }
    }

    static func pingIfDue() {
        let defaults = UserDefaults.standard
        guard isEnabled, !sending,
              UsagePing.isDue(lastPing: defaults.object(forKey: lastPingKey) as? Date, now: Date())
        else { return }
        let endpoint = defaults.string(forKey: endpointOverrideKey).flatMap(URL.init(string:)) ?? UsagePing.endpoint
        let path = UsagePing.path(appVersion: Updater.currentVersion, macOS: ProcessInfo.processInfo.operatingSystemVersion)
        var request = URLRequest(url: UsagePing.url(endpoint: endpoint, path: path), timeoutInterval: 10)
        request.setValue(UsagePing.userAgent(appVersion: Updater.currentVersion, macOS: ProcessInfo.processInfo.operatingSystemVersion),
                         forHTTPHeaderField: "User-Agent")
        request.setValue("*", forHTTPHeaderField: "Accept-Language")
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCache = nil
        let session = URLSession(configuration: config)
        sending = true
        session.dataTask(with: request) { _, response, _ in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            DispatchQueue.main.async {
                sending = false
                log.notice("usage ping \(path, privacy: .public) status \(status, privacy: .public)")
                if (200..<300).contains(status) { defaults.set(Date(), forKey: lastPingKey) }
            }
        }.resume()
        session.finishTasksAndInvalidate()
    }
}
