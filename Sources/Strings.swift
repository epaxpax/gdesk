import Foundation

enum L {
    static let isHungarian = Locale.preferredLanguages.first?.hasPrefix("hu") ?? false

    private static func t(_ en: String, _ hu: String) -> String { isHungarian ? hu : en }

    static var calendar: String { t("Calendar", "Naptár") }
    static var mail: String { t("Mail", "Levelek") }
    static var chat: String { t("Chat", "Chat") }
    static var meet: String { t("Meet", "Meet") }
    static var drive: String { t("Drive", "Drive") }

    static var about: String { t("About GDesk", "A GDesk névjegye") }
    static var checkUpdates: String { t("Check for Updates…", "Frissítések keresése…") }
    static var launchAtLogin: String { t("Launch at Login", "Indítás bejelentkezéskor") }
    static var fullScreenReminder: String { t("Full-Screen Meeting Reminder", "Teljes képernyős meeting-emlékeztető") }
    static var muteDuringCalls: String { t("Mute Notifications During Calls", "Értesítések némítása hívás közben") }
    static var defaultBrowser: String { t("Open Google Links in GDesk…", "Google-linkek megnyitása a GDeskben…") }
    static var hide: String { t("Hide GDesk", "GDesk elrejtése") }
    static var quit: String { t("Quit GDesk", "Kilépés") }

    static var edit: String { t("Edit", "Szerkesztés") }
    static var undo: String { t("Undo", "Visszavonás") }
    static var redo: String { t("Redo", "Ismét") }
    static var cut: String { t("Cut", "Kivágás") }
    static var copy: String { t("Copy", "Másolás") }
    static var paste: String { t("Paste", "Beillesztés") }
    static var selectAll: String { t("Select All", "Mindet kijelöl") }

    static var view: String { t("View", "Nézet") }
    static var reload: String { t("Reload", "Újratöltés") }
    static var zoomIn: String { t("Zoom In", "Nagyítás") }
    static var zoomOut: String { t("Zoom Out", "Kicsinyítés") }
    static var downloaded: String { t("Downloaded", "Letöltve") }
    static var downloadFailed: String { t("Download failed", "A letöltés nem sikerült") }
    static var chatSignedOut: String { t("Chat is signed out, chat notifications are paused", "A Chat kijelentkezett, a chat-értesítések szünetelnek") }
    static var chatNotResponding: String { t("Chat is not responding, reloading it", "A Chat nem válaszol, újratöltöm") }
    static var status: String { t("Status", "Állapot") }
    static var statusAutomatic: String { t("Automatic", "Automatikus") }
    static var statusDND: String { t("Do Not Disturb", "Ne zavarjanak") }
    static var statusAway: String { t("Away", "Távol") }
    static func duration(_ minutes: Int) -> String {
        minutes < 60 ? t("\(minutes) minutes", "\(minutes) perc") : t("\(minutes / 60) hour" + (minutes > 60 ? "s" : ""), "\(minutes / 60) óra")
    }
    static var reply: String { t("Reply", "Válasz") }
    static var send: String { t("Send", "Küldés") }
    static var replyPlaceholder: String { t("Message", "Üzenet") }
    static var replyFailed: String { t("Could not send the reply, the conversation is open in GDesk", "A választ nem sikerült elküldeni, a beszélgetés nyitva van a GDeskben") }
    static var quickOpen: String { t("Quick Open…", "Gyorskereső…") }
    static var searchConversations: String { t("Search conversations", "Beszélgetés keresése") }
    static var openInWindow: String { t("Open Conversation in Window", "Beszélgetés külön ablakban") }
    static var autoDND: String { t("Do Not Disturb During Calls", "Ne zavarjanak hívás közben") }
    static var joinMicMuted: String { t("Join Meetings with Mic Muted", "Csatlakozás némított mikrofonnal") }
    static var joinCameraOff: String { t("Join Meetings with Camera Off", "Csatlakozás kikapcsolt kamerával") }
    static var usageStats: String { t("Send Anonymous Usage Statistics", "Névtelen használati statisztika küldése") }
    static var statsPromptTitle: String { t("Help improve GDesk?", "Segítesz jobbá tenni a GDesk-et?") }
    static var statsPromptBody: String {
        t("GDesk can send the app version and the macOS version once a day, anonymously, to GoatCounter. Nothing else: no account, no name, no message content. You can turn it off any time in the menu bar menu.",
          "A GDesk naponta egyszer, névtelenül elküldheti a GoatCounternek az app és a macOS verzióját. Mást nem: se fiókot, se nevet, se üzenettartalmat. A menüsori menüben bármikor kikapcsolhatod.")
    }
    static var statsSend: String { t("Send anonymous stats", "Névtelen statisztika küldése") }
    static var statsDecline: String { t("No thanks", "Köszönöm, nem") }
    static var directMessage: String { t("Direct message", "Személyes") }
    static var group: String { t("Group", "Csoport") }
    static var space: String { t("Space", "Tér") }
    static var zoomTextOnly: String { t("Zoom Text Only", "Csak a szöveg nagyítása") }
    static var textSize: String { t("Text Size", "Betűméret") }
    static var actualSize: String { t("Actual Size", "Eredeti méret") }
    static var back: String { t("Back", "Vissza") }
    static var closeDocument: String { t("Close Document", "Dokumentum bezárása") }
    static var leavePage: String { t("Leave this page?", "Elhagyod az oldalt?") }
    static var leavePageInfo: String { t("Changes you made may not be saved.", "Lehet, hogy a módosítások még nincsenek elmentve.") }
    static var leave: String { t("Leave", "Kilépés") }
    static var stay: String { t("Stay", "Maradok") }
    static var forward: String { t("Forward", "Előre") }
    static var separateWindow: String { t("Meet in Separate Window", "Meet külön ablakban") }
    static var miniWindow: String { t("Mini Window", "Mini ablak") }
    static var closeMeet: String { t("Close Meet", "Meet bezárása") }
    static var fullScreen: String { t("Enter Full Screen", "Teljes képernyő") }

    static var call: String { t("Call", "Hívás") }
    static var incomingCall: String { t("Incoming call", "Bejövő hívás") }
    static var answerCall: String { t("Answer", "Felvesz") }
    static var declineCall: String { t("Decline", "Elutasít") }
    static var leaveCall: String { t("Leave Call", "Hívás bontása") }
    static var toggleMic: String { t("Toggle Microphone", "Mikrofon ki/be") }
    static var toggleCamera: String { t("Toggle Camera", "Kamera ki/be") }
    static var joinNext: String { t("Join Next Meeting", "Csatlakozás a következő meetinghez") }

    static var window: String { t("Window", "Ablak") }
    static var mainWindow: String { t("Main Window", "Főablak") }
    static var minimize: String { t("Minimize", "Kis méret") }
    static var close: String { t("Close", "Bezárás") }

    static var today: String { t("Today", "Ma") }
    static var tomorrow: String { t("Tomorrow", "Holnap") }
    static var noMoreMeetings: String { t("No more meetings today", "Nincs több mai meeting") }
    static var addGoogleAccount: String { t("Add Your Google Account to Calendar…", "Google-fiók hozzáadása a Naptárhoz…") }
    static var noGoogleCalendarTitle: String { t("No Google calendar found", "Nincs Google-naptár") }
    static var noGoogleCalendarBody: String {
        t("Add your Google account in System Settings → Internet Accounts with Calendars on, so meetings show up in the menu bar.",
          "Add hozzá a Google-fiókodat a Rendszerbeállítások → Internetes fiókok alatt, a Naptárak bekapcsolásával, hogy a meetingek megjelenjenek a menüsoron.")
    }
    static var loadingCalendar: String { t("Loading calendar…", "Naptár betöltése…") }
    static var grantCalendar: String { t("Allow Calendar Access…", "Naptár-hozzáférés engedélyezése…") }
    static var join: String { t("Join", "Csatlakozás") }
    static var open: String { t("Open", "Megnyitás") }
    static var dismiss: String { t("Dismiss", "Elvetés") }
    static var openGDesk: String { t("Open GDesk", "GDesk megnyitása") }
    static var newEmail: String { t("New Email", "Új levél") }
    static var newEvent: String { t("New Event", "Új esemény") }
    static var instantMeeting: String { t("Start Instant Meeting", "Azonnali meeting") }
    static var searchDrive: String { t("Search Drive…", "Keresés a Drive-ban…") }
    static var search: String { t("Search", "Keresés") }
    static var cancel: String { t("Cancel", "Mégse") }
    static var inCall: String { t("In a call", "Hívásban") }
    static var now: String { t("Now", "Most") }
    static var min: String { t("min", "p") }
    static var meeting: String { t("Meeting", "Meeting") }
    static var hour: String { t("h", "ó") }
    static var hideMeetingTitles: String { t("Hide Meeting Titles in Menu Bar", "Meeting-címek elrejtése a menüsorban") }
    static var untitled: String { t("(no title)", "(nincs cím)") }

    static func unread(_ count: Int) -> String { t("\(count) unread", "\(count) olvasatlan") }
    static func noUnread() -> String { t("no unread", "nincs olvasatlan") }

    static func startsAt(_ time: String) -> String { t("Starts at \(time)", "\(time)-kor kezdődik") }
    static func startedAt(_ time: String) -> String { t("Started at \(time)", "Most kezdődött (\(time))") }
    static func startsIn(_ minutes: Int) -> String {
        minutes <= 0 ? t("Starting now", "Most kezdődik") : t("Starts in \(minutes) min", "\(minutes) perc múlva kezdődik")
    }
    static var chatLabel: String { t("💬 Chat", "💬 Chat") }
    static var mailLabel: String { t("✉️ Mail", "✉️ Levél") }
    static var newChat: String { t("New chat message", "Új chat-üzenet") }
    static var newMail: String { t("New email", "Új levél") }
    static func missedDuringCall(_ count: Int) -> String {
        t("\(count) message(s) arrived during your call", "\(count) üzenet jött a hívás alatt")
    }
    static var afterCall: String { t("Call ended", "Vége a hívásnak") }

    static var alertOK: String { t("OK", "OK") }
    static var sendEmail: String { t("Email", "E-mail") }
    static var scheduleMeeting: String { t("Schedule", "Időpont") }
    static var chatWith: String { t("Chat", "Chat") }
    static var copyEmail: String { t("Copy email", "E-mail másolása") }
    static var emailCopied: String { t("Email copied", "E-mail kimásolva") }
    static var noEmail: String { t("No email in the calendar invite", "Nincs e-mail a meghívóban") }
    static var updateAvailable: String { t("A new version is available", "Új verzió érhető el") }
    static func updateBody(_ version: String) -> String { t("GDesk \(version) is available on GitHub.", "A GDesk \(version) letölthető a GitHubról.") }
    static var upToDate: String { t("GDesk is up to date", "A GDesk naprakész") }
    static var download: String { t("Download", "Letöltés") }

    static var defaultBrowserTitle: String { t("Open Google links in GDesk?", "Google-linkek megnyitása a GDeskben?") }
    static var defaultBrowserBody: String {
        t("GDesk becomes your default browser. Meet, Calendar, Mail, Chat and Drive links open in GDesk; every other link is passed on to your current browser.",
          "A GDesk lesz az alapértelmezett böngésző. A Meet-, Naptár-, Levél-, Chat- és Drive-linkek a GDeskben nyílnak, minden más link a mostani böngésződbe megy tovább.")
    }
    static var restoreBrowser: String { t("Restore Previous Browser", "Előző böngésző visszaállítása") }
    static var continueLabel: String { t("Continue", "Tovább") }

}
