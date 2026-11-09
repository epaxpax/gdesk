import AppKit

enum Updater {
    static var repo: String? { Bundle.main.object(forInfoDictionaryKey: "GDeskRepository") as? String }
    static var currentVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    static func check(interactive: Bool) {
        guard let repo, !repo.isEmpty,
              let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest")
        else { return }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: request) { data, _, _ in
            guard let data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String,
                  let page = (json["html_url"] as? String).flatMap(URL.init(string:))
            else { return }
            let latest = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            DispatchQueue.main.async {
                if isNewer(latest, than: currentVersion) {
                    let alert = NSAlert()
                    alert.messageText = L.updateAvailable
                    alert.informativeText = L.updateBody(latest)
                    alert.addButton(withTitle: L.download)
                    alert.addButton(withTitle: L.cancel)
                    NSApp.activate()
                    if alert.runModal() == .alertFirstButtonReturn { Browser.openExternal(page) }
                } else if interactive {
                    let alert = NSAlert()
                    alert.messageText = L.upToDate
                    alert.informativeText = currentVersion
                    alert.runModal()
                }
            }
        }.resume()
    }

    static func isNewer(_ a: String, than b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
