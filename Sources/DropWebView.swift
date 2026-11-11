import AppKit
import UniformTypeIdentifiers
import WebKit

final class DropWebView: WKWebView {
    var dropsToComposer = false
    private static let maxBytes = 50 * 1024 * 1024
    private var visibleSibling: DropWebView? {
        guard isHidden else { return nil }
        return superview?.subviews.lazy.compactMap { $0 as? DropWebView }.first { !$0.isHidden }
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if let target = visibleSibling { return target.draggingEntered(sender) }
        let op = super.draggingEntered(sender)
        WebPane.log.notice("drag entered \(self.url?.host ?? "-", privacy: .public) op \(op.rawValue) files \(Self.files(sender).count)")
        return op.isEmpty && !Self.files(sender).isEmpty ? .copy : op
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        if let target = visibleSibling { return target.draggingUpdated(sender) }
        let op = super.draggingUpdated(sender)
        return op.isEmpty && !Self.files(sender).isEmpty ? .copy : op
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        if let target = visibleSibling { return target.draggingExited(sender) }
        super.draggingExited(sender)
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        if let target = visibleSibling { return target.prepareForDragOperation(sender) }
        return super.prepareForDragOperation(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        if let target = visibleSibling { return target.performDragOperation(sender) }
        let files = Self.files(sender)
        if dropsToComposer, !files.isEmpty {
            super.draggingExited(sender)
            inject(files, at: convert(sender.draggingLocation, from: nil))
            return true
        }
        let handled = super.performDragOperation(sender)
        WebPane.log.notice("drag perform \(self.url?.host ?? "-", privacy: .public) handled \(handled) files \(files.count)")
        guard !handled, !files.isEmpty else { return handled }
        inject(files, at: convert(sender.draggingLocation, from: nil))
        return true
    }

    override func concludeDragOperation(_ sender: NSDraggingInfo?) {
        if let target = visibleSibling { return target.concludeDragOperation(sender) }
        super.concludeDragOperation(sender)
    }

    private static func files(_ sender: NSDraggingInfo) -> [URL] {
        sender.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                                              options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    private func inject(_ urls: [URL], at point: NSPoint) {
        let files: [[String: String]] = urls.compactMap { url in
            guard let data = try? Data(contentsOf: url), data.count <= Self.maxBytes else { return nil }
            let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            return ["name": url.lastPathComponent, "type": type, "data": data.base64EncodedString()]
        }
        guard !files.isEmpty else { return }
        let scale = pageZoom * magnification
        let x = point.x / scale
        let y = (isFlipped ? point.y : bounds.height - point.y) / scale
        let js = """
        const dt = new DataTransfer();
        for (const f of files) {
          const bin = atob(f.data), buf = new Uint8Array(bin.length);
          for (let i = 0; i < bin.length; i++) buf[i] = bin.charCodeAt(i);
          dt.items.add(new File([buf], f.name, { type: f.type }));
        }
        const visible = (e) => e.getClientRects().length > 0;
        const composer = [...document.querySelectorAll('[contenteditable="true"][role="textbox"], textarea')].filter(visible).pop();
        const target = composer || document.elementFromPoint(x, y) || document.body;
        const r = target.getBoundingClientRect(), cx = r.left + r.width / 2, cy = r.top + r.height / 2;
        let dropped = false;
        for (const type of ['dragenter', 'dragover', 'drop']) {
          const ev = new DragEvent(type, { bubbles: true, cancelable: true, composed: true,
            clientX: cx, clientY: cy, dataTransfer: dt });
          target.dispatchEvent(ev);
          if (type === 'drop') dropped = ev.defaultPrevented;
        }
        if (!dropped && composer) {
          composer.focus();
          const ev = new ClipboardEvent('paste', { bubbles: true, cancelable: true, composed: true, clipboardData: dt });
          composer.dispatchEvent(ev);
          return 'paste ' + ev.defaultPrevented;
        }
        return (composer ? 'composer ' : 'point ') + target.tagName + ' drop ' + dropped;
        """
        callAsyncJavaScript(js, arguments: ["files": files, "x": x, "y": y], in: nil, in: .page) { result in
            WebPane.log.notice("drop injected \(String(describing: try? result.get()), privacy: .public)")
        }
    }
}
