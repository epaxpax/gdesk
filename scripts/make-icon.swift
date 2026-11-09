import AppKit

let out = CommandLine.arguments[1]
let variant = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "B"
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func rgb(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: 1)
}

func symbol(_ name: String, in rect: NSRect, scale: CGFloat, color: NSColor) {
    let config = NSImage.SymbolConfiguration(pointSize: rect.height * scale, weight: .semibold)
        .applying(.init(paletteColors: [color]))
    guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
    else { return }
    let s = image.size
    image.draw(in: NSRect(x: rect.midX - s.width / 2, y: rect.midY - s.height / 2, width: s.width, height: s.height))
}

func render(_ px: Int) -> Data {
    let size = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let inset = size * 0.1
    let rect = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let path = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.225, yRadius: rect.width * 0.225)

    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shadow.shadowOffset = NSSize(width: 0, height: -size * 0.012)
    shadow.shadowBlurRadius = size * 0.03
    shadow.set()

    if variant == "A" {
        NSGradient(colors: [rgb(0xFFFFFF), rgb(0xE6EAF0)])!.draw(in: path, angle: -90)
        NSGraphicsContext.current?.restoreGraphicsState()
        let gap = rect.width * 0.06
        let pad = rect.width * 0.14
        let tile = (rect.width - pad * 2 - gap) / 2
        let tiles: [(String, UInt32, UInt32)] = [
            ("calendar", 0x4C8DFF, 0x2563EB), ("envelope.fill", 0xFF6B6B, 0xE11D48),
            ("bubble.left.fill", 0x34D399, 0x059669), ("video.fill", 0xFBBF24, 0xF59E0B),
        ]
        for (i, t) in tiles.enumerated() {
            let col = CGFloat(i % 2), row = CGFloat(1 - i / 2)
            let r = NSRect(x: rect.minX + pad + col * (tile + gap), y: rect.minY + pad + row * (tile + gap),
                           width: tile, height: tile)
            let p = NSBezierPath(roundedRect: r, xRadius: tile * 0.28, yRadius: tile * 0.28)
            NSGradient(colors: [rgb(t.1), rgb(t.2)])!.draw(in: p, angle: -90)
            symbol(t.0, in: r, scale: 0.42, color: .white)
        }
    } else {
        NSGradient(colors: [rgb(0x1E3A8A), rgb(0x0F172A)])!.draw(in: path, angle: -90)
        NSGraphicsContext.current?.restoreGraphicsState()
        let win = rect.insetBy(dx: rect.width * 0.16, dy: rect.width * 0.2)
        let wp = NSBezierPath(roundedRect: win, xRadius: win.width * 0.1, yRadius: win.width * 0.1)
        NSColor.white.setFill(); wp.fill()
        let side = NSRect(x: win.minX, y: win.minY, width: win.width * 0.24, height: win.height)
        NSGraphicsContext.current?.saveGraphicsState()
        wp.addClip()
        rgb(0xDCE4F2).setFill(); side.fill()
        NSGraphicsContext.current?.restoreGraphicsState()
        let colors: [UInt32] = [0x2563EB, 0xE11D48, 0x059669]
        for (i, c) in colors.enumerated() {
            let d = side.width * 0.36
            let y = side.maxY - side.width * 0.45 - CGFloat(i) * d * 1.7 - d
            rgb(c).setFill()
            NSBezierPath(ovalIn: NSRect(x: side.midX - d / 2, y: y, width: d, height: d)).fill()
        }
        let main = NSRect(x: side.maxX, y: win.minY, width: win.width - side.width, height: win.height)
        symbol("video.fill", in: main, scale: 0.36, color: rgb(0x2563EB))
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try! render(base).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base).png"))
    try! render(base * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base)@2x.png"))
}
