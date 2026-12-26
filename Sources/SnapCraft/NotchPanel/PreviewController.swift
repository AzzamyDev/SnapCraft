import AppKit
import ImageIO
import QuickLookUI
import SnapCore

/// Preview besar untuk hasil yang diklik di panel. Tidak mengaktifkan app, jadi app yang dipakai tetap di depan.
@MainActor
final class PreviewController {
    private(set) var shown: UUID?
    var onKey: (NSEvent) -> Bool = { _ in false }
    var onClose: () -> Void = {}
    private var window: PreviewWindow?
    private var content: NSView?
    /// Teks tombolnya dibuat sekali, jadi window dibuat ulang jika bahasa berganti.
    private var builtFor: AppLanguage?

    /// `limit` adalah tepi bawah panel hasil, supaya preview tidak menutupinya.
    func show(_ shot: Shot, url: URL, on screen: NSScreen, below limit: CGFloat) -> Bool {
        guard FileManager.default.isReadableFile(atPath: url.path), let view = makeContent(shot, url: url) else { return false }
        if builtFor != Localization.shared.current { window = nil }
        let window = self.window ?? makeWindow()
        builtFor = Localization.shared.current
        self.window = window
        removeContent()
        content = view
        shown = shot.id

        window.setFrame(PreviewLayout.frame(CGSize(width: shot.width, height: shot.height), scale: screen.backingScaleFactor, visible: screen.visibleFrame, below: limit), display: false)
        window.setAccessibilityLabel("Preview \(L(stored: shot.label))")
        view.frame = window.contentView!.bounds
        view.autoresizingMask = [.width, .height]
        window.contentView!.addSubview(view, positioned: .below, relativeTo: nil)
        if let view = view as? QLPreviewView { view.previewItem = url as NSURL }
        window.makeKeyAndOrderFront(nil)
        // Panah dan Page Down langsung menggeser gambar panjang.
        if view is NSScrollView { window.makeFirstResponder(view) }
        return true
    }

    func close() {
        guard shown != nil else { return }
        shown = nil
        removeContent()
        window?.orderOut(nil)
        onClose()
    }

    private func makeContent(_ shot: Shot, url: URL) -> NSView? {
        if shot.kind != .video, PreviewLayout.isTall(CGSize(width: shot.width, height: shot.height)) {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
            let scroll = TallScrollView()
            scroll.hasVerticalScroller = true
            scroll.drawsBackground = false
            scroll.documentView = TallImageView(image)
            return scroll
        }
        let view = QLPreviewView(frame: .zero, style: .normal)
        view?.autostarts = true
        view?.shouldCloseWithWindow = false
        return view
    }

    /// Ditutup dulu supaya video berhenti diputar.
    private func removeContent() {
        (content as? QLPreviewView)?.close()
        content?.removeFromSuperview()
        content = nil
    }

    private func makeWindow() -> PreviewWindow {
        let window = PreviewWindow(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.title = "Preview SnapCraft"
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.onKey = { [weak self] in self?.onKey($0) ?? false }
        window.onResign = { [weak self] in self?.close() }

        let root = NSView()
        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor(white: 0.11, alpha: 1).cgColor
        root.layer?.cornerRadius = 12
        root.layer?.masksToBounds = true
        let image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: L("Tutup preview"))!
            .withSymbolConfiguration(.init(pointSize: 20, weight: .semibold).applying(.init(paletteColors: [.white, .black.withAlphaComponent(0.7)])))!
        let button = PointerButton(image: image, target: self, action: #selector(closeClicked))
        button.isBordered = false
        button.toolTip = L("Tutup (Esc)")
        button.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(button)
        NSLayoutConstraint.activate([
            button.topAnchor.constraint(equalTo: root.topAnchor, constant: 8),
            button.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -8),
            button.widthAnchor.constraint(equalToConstant: 28), button.heightAnchor.constraint(equalToConstant: 28),
        ])
        window.contentView = root
        return window
    }

    @objc private func closeClicked() { close() }
}

private final class TallScrollView: NSScrollView {
    override func tile() {
        super.tile()
        (documentView as? TallImageView)?.fit(width: contentSize.width)
    }
}

/// Selebar area yang terlihat; hanya bagian yang tampak yang digambar.
private final class TallImageView: NSView {
    private let image: CGImage
    init(_ image: CGImage) {
        self.image = image
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    func fit(width: CGFloat) {
        let size = CGSize(width: width, height: (width * CGFloat(image.height) / CGFloat(image.width)).rounded())
        if width > 0, frame.size != size { setFrameSize(size) }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, bounds.width > 0 else { return }
        let scale = CGFloat(image.width) / bounds.width, dirty = dirtyRect.intersection(bounds)
        let part = CGRect(x: 0, y: dirty.minY * scale, width: CGFloat(image.width), height: dirty.height * scale).integral
            .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard !part.isEmpty, let piece = image.cropping(to: part) else { return }
        context.interpolationQuality = .high
        context.translateBy(x: 0, y: part.maxY / scale)
        context.scaleBy(x: 1, y: -1)
        context.draw(piece, in: CGRect(x: 0, y: 0, width: bounds.width, height: part.height / scale))
    }
}

private final class PreviewWindow: NSPanel {
    var onKey: (NSEvent) -> Bool = { _ in false }
    var onResign: () -> Void = {}
    override var canBecomeKey: Bool { true }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, onKey(event) { return }
        super.sendEvent(event)
    }
    /// Klik di app lain menutup preview.
    override func resignKey() {
        super.resignKey()
        onResign()
    }
}
