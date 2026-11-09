import AppKit

enum Avatar {
    private static let cache = NSCache<NSURL, NSImage>()
    private static var waiting: [URL: [(NSImage) -> Void]] = [:]

    static func load(_ url: URL, _ done: @escaping (NSImage) -> Void) {
        if let image = cache.object(forKey: url as NSURL) { return done(image) }
        if waiting[url] != nil { return waiting[url]!.append(done) }
        waiting[url] = [done]
        URLSession.shared.dataTask(with: url) { data, _, _ in
            let image = data.flatMap(NSImage.init(data:))
            DispatchQueue.main.async {
                let callbacks = waiting.removeValue(forKey: url) ?? []
                guard let image else { return }
                cache.setObject(image, forKey: url as NSURL)
                callbacks.forEach { $0(image) }
            }
        }.resume()
    }
}
