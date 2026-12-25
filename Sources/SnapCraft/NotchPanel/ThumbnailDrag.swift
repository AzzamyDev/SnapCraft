import AppKit
import SwiftUI

/// Klik untuk memilih dan melihat preview, seret untuk memindahkan salinan ke app lain.
struct ThumbnailDrag: NSViewRepresentable {
    let label: String
    let isSelected: Bool
    let image: NSImage?
    let url: () -> URL?
    let onClick: () -> Void
    let onDragging: (Bool) -> Void

    func makeNSView(context: Context) -> ThumbnailDragView { ThumbnailDragView() }
    func updateNSView(_ view: ThumbnailDragView, context: Context) {
        view.source = self
        view.setAccessibilityLabel(label)
        view.setAccessibilitySelected(isSelected)
    }
}

final class ThumbnailDragView: NSView, NSDraggingSource {
    var source: ThumbnailDrag?
    private var start: NSPoint?

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var needsPanelToBecomeKey: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityPerformPress() -> Bool { source?.onClick(); return true }

    override func mouseDown(with event: NSEvent) { start = event.locationInWindow }
    override func mouseUp(with event: NSEvent) {
        // Klik kedua dari klik ganda diabaikan supaya preview tidak langsung tertutup.
        if start != nil, event.clickCount <= 1 { source?.onClick() }
        start = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start, hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 4 else { return }
        self.start = nil
        guard let source, let url = source.url() else { return }
        let item = NSDraggingItem(pasteboardWriter: url as NSURL)
        item.setDraggingFrame(bounds, contents: source.image)
        source.onDragging(true)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    /// Selalu salin: Finder tidak boleh memindahkan file asli.
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }
    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }
    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) { source?.onDragging(false) }
}
