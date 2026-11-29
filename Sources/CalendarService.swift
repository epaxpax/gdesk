import AppKit
import EventKit
import UserNotifications

struct Meeting {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let meetURL: URL?

    var isNow: Bool { start <= Date() && end > Date() }
}

struct Attendee {
    let name: String
    let email: String
}

final class CalendarService: NSObject {
    enum Access { case unknown, granted, denied }

    private let store = EKEventStore()
    private var timer: Timer?
    private var notified = Set<String>()
    private var queriedDay: Date?

    private(set) var access: Access = .unknown
    private(set) var meetings: [Meeting] = []
    private(set) var hasGoogleCalendar = true

    var onChange: (() -> Void)?
    var onAlert: ((Meeting) -> Void)?

    static var fullScreenReminder: Bool {
        get { UserDefaults.standard.object(forKey: "fullScreenReminder") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "fullScreenReminder") }
    }

    static let alertLeadTime: TimeInterval = 60

    static let internetAccountsURL = URL(string: "x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension")!

    static func openInternetAccounts() {
        if !NSWorkspace.shared.open(internetAccountsURL),
           let fallback = URL(string: "x-apple.systempreferences:com.apple.preferences.internetaccounts") {
            NSWorkspace.shared.open(fallback)
        }
    }

    func start() {
        store.requestFullAccessToEvents { [weak self] granted, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.access = granted ? .granted : .denied
                self.reload()
            }
        }

        NotificationCenter.default.addObserver(
            self, selector: #selector(storeChanged), name: .EKEventStoreChanged, object: store)

        timer = Timer.repeating(20) { [weak self] in self?.tick() }
    }

    private func tick() {
        let now = Date()
        guard access == .granted, Calendar.current.startOfDay(for: now) == queriedDay else { return reload() }
        meetings.removeAll { $0.end <= now }
        checkAlerts(now: now)
        onChange?()
    }

    @objc private func storeChanged() {
        DispatchQueue.main.async { self.reload() }
    }

    func reload() {
        guard access == .granted else {
            meetings = []
            onChange?()
            return
        }
        let now = Date()
        let cal = Calendar.current
        queriedDay = cal.startOfDay(for: now)
        let end = cal.date(byAdding: .day, value: 2, to: cal.startOfDay(for: now))!
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-3600), end: end, calendars: nil)

        meetings = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.status != .canceled && $0.endDate > now && !Self.declined($0) }
            .sorted { $0.startDate < $1.startDate }
            .map {
                Meeting(id: $0.calendarItemIdentifier, title: $0.title ?? L.untitled,
                        start: $0.startDate, end: $0.endDate, meetURL: Self.meetLink(in: $0))
            }
        hasGoogleCalendar = meetings.contains { $0.meetURL != nil } || store.calendars(for: .event).contains(where: Self.isGoogle)
        checkGoogleHint()
        checkAlerts(now: now)
        onChange?()
    }

    var nextMeeting: Meeting? {
        meetings.first { $0.isNow } ?? meetings.first
    }

    var nextJoinable: Meeting? {
        meetings.first { $0.meetURL != nil && $0.start.timeIntervalSinceNow < 15 * 60 }
    }

    private static func isGoogle(_ calendar: EKCalendar) -> Bool {
        guard calendar.source.sourceType == .calDAV else { return false }
        let names = [calendar.source.title, calendar.title].map { $0.lowercased() }
        return names.contains { $0.contains("google") || $0.contains("gmail.com") } || calendar.title.contains("@")
    }

    private func checkGoogleHint() {
        let key = "googleCalendarHintShown"
        guard !hasGoogleCalendar, !UserDefaults.standard.bool(forKey: key) else { return }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized else { return }
            DispatchQueue.main.async {
                guard !UserDefaults.standard.bool(forKey: key) else { return }
                UserDefaults.standard.set(true, forKey: key)
                Notifier.shared.googleCalendarMissing()
            }
        }
    }

    private static func declined(_ event: EKEvent) -> Bool {
        event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false
    }

    private static let meetRegex = try! NSRegularExpression(
        pattern: #"https://meet\.google\.com/[a-z]{3,4}-[a-z]{4}-[a-z]{3,4}"#, options: [.caseInsensitive])

    static func meetLink(in event: EKEvent) -> URL? {
        let sources = [event.url?.absoluteString, event.location, event.notes].compactMap { $0 }
        for text in sources {
            let range = NSRange(text.startIndex..., in: text)
            if let match = meetRegex.firstMatch(in: text, range: range),
               let r = Range(match.range, in: text) {
                return URL(string: String(text[r]))
            }
        }
        return nil
    }

    static func meetCode(_ url: URL?) -> String? {
        guard let url, url.host?.lowercased() == "meet.google.com" else { return nil }
        let code = url.path.split(separator: "/").first.map { $0.lowercased() } ?? ""
        return code.range(of: #"^[a-z]{3,4}-[a-z]{4}-[a-z]{3,4}$"#, options: .regularExpression) != nil ? code : nil
    }

    func attendees(forMeet url: URL?) -> [Attendee] {
        guard access == .granted else { return [] }
        let now = Date()
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-6 * 3600),
                                                 end: now.addingTimeInterval(6 * 3600), calendars: nil)
        let events = store.events(matching: predicate).filter { !$0.isAllDay && $0.status != .canceled }
        let code = Self.meetCode(url)
        let event = events.first { code != nil && Self.meetCode(Self.meetLink(in: $0)) == code }
            ?? events.first { $0.startDate <= now && $0.endDate > now && Self.meetLink(in: $0) != nil }
        return (event?.attendees ?? []).compactMap { participant in
            guard participant.participantType != .room, participant.participantType != .resource,
                  participant.url.scheme?.lowercased() == "mailto" else { return nil }
            let email = participant.url.absoluteString.dropFirst("mailto:".count).removingPercentEncoding ?? ""
            guard email.contains("@") else { return nil }
            return Attendee(name: participant.name ?? "", email: email)
        }
    }

    private static func tokens(_ text: String) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .sorted()
    }

    static func email(for name: String, in attendees: [Attendee]) -> String? {
        let wanted = tokens(name)
        guard !wanted.isEmpty else { return nil }
        let matches = attendees.filter { attendee in
            let local = String(attendee.email.split(separator: "@").first ?? "")
            return tokens(attendee.name) == wanted || tokens(local) == wanted
        }
        let emails = Set(matches.map { $0.email.lowercased() })
        return emails.count == 1 ? matches.first?.email : nil
    }

    // MARK: Alerts

    private func checkAlerts(now: Date) {
        let cutoff = now.timeIntervalSince1970 - 3600
        notified = notified.filter { (Double($0.split(separator: "|").last ?? "") ?? 0) > cutoff }
        for meeting in meetings {
            let key = "\(meeting.id)|\(meeting.start.timeIntervalSince1970)"
            let until = meeting.start.timeIntervalSince(now)
            guard until <= Self.alertLeadTime, until > -120, !notified.contains(key) else { continue }
            notified.insert(key)
            Notifier.shared.meeting(meeting, startsIn: until)
            onAlert?(meeting)
        }
    }
}
