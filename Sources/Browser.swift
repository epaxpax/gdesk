import AppKit

enum Browser {
    private static let previousKey = "previousDefaultBrowser"
    private static let probe = URL(string: "https://example.com")!

    static var isDefault: Bool {
        NSWorkspace.shared.urlForApplication(toOpen: probe)?.standardizedFileURL == Bundle.main.bundleURL.standardizedFileURL
    }

    static var fallbackBrowser: URL? {
        if let path = UserDefaults.standard.string(forKey: previousKey),
           FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        let own = Bundle.main.bundleURL.standardizedFileURL
        let candidates = NSWorkspace.shared.urlsForApplications(toOpen: probe).filter { $0.standardizedFileURL != own }
        return candidates.first { $0.lastPathComponent == "Safari.app" } ?? candidates.first
    }

    static func isWeb(_ url: URL) -> Bool {
        ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "")
    }

    static func openExternal(_ url: URL) {
        guard isWeb(url) else { return }
        if isDefault, let browser = fallbackBrowser {
            NSWorkspace.shared.open([url], withApplicationAt: browser, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    static func becomeDefault() {
        if !isDefault, let current = NSWorkspace.shared.urlForApplication(toOpen: probe) {
            UserDefaults.standard.set(current.path, forKey: previousKey)
        }
        for scheme in ["http", "https"] {
            NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpenURLsWithScheme: scheme) { _ in }
        }
    }

    static func restorePrevious() {
        guard let browser = fallbackBrowser else { return }
        for scheme in ["http", "https"] {
            NSWorkspace.shared.setDefaultApplication(at: browser, toOpenURLsWithScheme: scheme) { _ in }
        }
    }
}
