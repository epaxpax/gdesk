import AppKit
import UserNotifications

final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    var onJoin: ((URL) -> Void)?
    var onOpen: ((Service, String?) -> Void)?
    var onReply: ((String, String) -> Void)?

    private var lastWebNotification: [Service: Date] = [:]
    private var suppressed = 0

    var inCall = false {
        didSet {
            guard oldValue != inCall else { return }
            if inCall {
                suppressed = 0
            } else if suppressed > 0 {
                let content = UNMutableNotificationContent()
                content.title = L.afterCall
                content.body = L.missedDuringCall(suppressed)
                content.sound = .default
                content.userInfo = ["service": Service.chat.rawValue]
                post(content)
                suppressed = 0
            }
        }
    }

    static var muteDuringCalls: Bool {
        get { UserDefaults.standard.object(forKey: "muteDuringCalls") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "muteDuringCalls") }
    }

    func start() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let join = UNNotificationAction(identifier: "JOIN", title: L.join, options: [.foreground])
        let open = UNNotificationAction(identifier: "OPEN", title: L.open, options: [.foreground])
        let reply = UNTextInputNotificationAction(identifier: "REPLY", title: L.reply, options: [],
                                                  textInputButtonTitle: L.send, textInputPlaceholder: L.replyPlaceholder)
        center.setNotificationCategories([
            UNNotificationCategory(identifier: "MEETING", actions: [join], intentIdentifiers: []),
            UNNotificationCategory(identifier: "MESSAGE", actions: [open], intentIdentifiers: []),
            UNNotificationCategory(identifier: "CHAT", actions: [reply, open], intentIdentifiers: []),
        ])
        center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func meeting(_ meeting: Meeting, startsIn seconds: TimeInterval) {
        let content = UNMutableNotificationContent()
        content.title = meeting.title
        let time = meeting.start.formatted(date: .omitted, time: .shortened)
        content.subtitle = L.meeting
        content.body = seconds > 0 ? L.startsAt(time) : L.startedAt(time)
        content.sound = .default
        content.threadIdentifier = "meeting"
        content.categoryIdentifier = "MEETING"
        if let url = meeting.meetURL {
            content.userInfo = ["url": url.absoluteString]
        } else {
            content.userInfo = ["service": Service.calendar.rawValue]
        }
        post(content)
    }

    func message(from service: Service, title: String, body: String, target: String? = nil, icon: URL? = nil, quiet: Bool = false) {
        lastWebNotification[service] = Date()
        if shouldSuppress(important: service == .chat && !quiet) { return }
        let content = UNMutableNotificationContent()
        content.subtitle = service == .chat ? L.chatLabel : L.mailLabel
        content.title = title
        content.body = body
        content.sound = .default
        content.threadIdentifier = "\(service.rawValue)"
        content.categoryIdentifier = "MESSAGE"
        content.userInfo = ["service": service.rawValue, "target": target ?? ""]
        if quiet { content.sound = nil }
        if let target {
            content.threadIdentifier = target
            if service == .chat { content.categoryIdentifier = "CHAT" }
        }
        guard let icon else { return post(content) }
        Self.avatar(icon) { [weak self] file in
            if let file, let attachment = try? UNNotificationAttachment(identifier: "avatar", url: file) {
                content.attachments = [attachment]
            }
            WebPane.log.notice("notification avatar \(content.attachments.isEmpty ? "missing" : "attached", privacy: .public)")
            self?.post(content)
        }
    }

    private static func avatar(_ url: URL, completion: @escaping (URL?) -> Void) {
        var request = URLRequest(url: url, timeoutInterval: 3)
        request.cachePolicy = .returnCacheDataElseLoad
        URLSession.shared.dataTask(with: request) { data, _, _ in
            var file: URL?
            if let data, let image = NSImage(data: data), let tiff = image.tiffRepresentation,
               let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                let target = FileManager.default.temporaryDirectory.appendingPathComponent("gdesk-avatar-\(UUID().uuidString).png")
                if (try? png.write(to: target)) != nil { file = target }
            }
            DispatchQueue.main.async { completion(file) }
        }.resume()
    }

    func downloaded(_ file: URL) {
        let content = UNMutableNotificationContent()
        content.title = L.downloaded
        content.body = file.lastPathComponent
        content.userInfo = ["file": file.path]
        post(content)
    }

    func downloadFailed(_ name: String) {
        let content = UNMutableNotificationContent()
        content.title = L.downloadFailed
        content.body = name
        post(content)
    }

    func googleCalendarMissing() {
        let content = UNMutableNotificationContent()
        content.title = L.noGoogleCalendarTitle
        content.body = L.noGoogleCalendarBody
        content.userInfo = ["settings": CalendarService.internetAccountsURL.absoluteString]
        post(content)
    }

    func warning(_ text: String) {
        let content = UNMutableNotificationContent()
        content.title = "GDesk"
        content.body = text
        content.sound = .default
        content.userInfo = ["service": Service.chat.rawValue]
        post(content)
    }

    func unreadIncreased(for service: Service, to count: Int) {
        if let last = lastWebNotification[service], Date().timeIntervalSince(last) < 30 { return }
        if shouldSuppress(important: false) { return }
        let content = UNMutableNotificationContent()
        content.subtitle = service == .chat ? L.chatLabel : L.mailLabel
        content.title = service == .chat ? L.newChat : L.newMail
        content.body = L.unread(count)
        content.sound = .default
        content.threadIdentifier = "\(service.rawValue)"
        content.categoryIdentifier = "MESSAGE"
        content.userInfo = ["service": service.rawValue]
        post(content)
    }

    private func shouldSuppress(important: Bool) -> Bool {
        guard inCall && Self.muteDuringCalls && !important else { return false }
        suppressed += 1
        return true
    }

    private func post(_ content: UNNotificationContent) {
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        if let reply = response as? UNTextInputNotificationResponse, let target = info["target"] as? String, !target.isEmpty {
            let text = reply.userText.trimmingCharacters(in: .whitespacesAndNewlines)
            DispatchQueue.main.async { if !text.isEmpty { self.onReply?(target, text) } }
            return completionHandler()
        }
        DispatchQueue.main.async {
            if let string = info["url"] as? String, let url = URL(string: string) {
                self.onJoin?(url)
            } else if info["settings"] != nil {
                CalendarService.openInternetAccounts()
            } else if let path = info["file"] as? String {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            } else if let raw = info["service"] as? Int, let service = Service(rawValue: raw) {
                let target = info["target"] as? String
                self.onOpen?(service, target?.isEmpty == false ? target : nil)
            }
        }
        completionHandler()
    }
}
