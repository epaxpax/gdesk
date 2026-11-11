import AppKit
import Quartz

final class FilePreview: NSObject, QLPreviewPanelDataSource {
    static let shared = FilePreview()
    private var file: URL?

    func show(_ url: URL) {
        file = url
        guard let panel = QLPreviewPanel.shared() else { return NSWorkspace.shared.activateFileViewerSelecting([url]) }
        panel.dataSource = self
        panel.reloadData()
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { file == nil ? 0 : 1 }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! { file as NSURL? }
}
