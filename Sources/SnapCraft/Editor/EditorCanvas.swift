import AppKit
import SnapCore
import SwiftUI

struct EditorCanvas: NSViewRepresentable {
    let model: EditorModel
    let actions: EditorActions
    // Dibaca di sini supaya kanvas digambar ulang saat berubah.
    let document: EditorDocument
    let tool: EditorTool
    let selectedID: UUID?

    init(model: EditorModel, actions: EditorActions) {
        self.model = model
        self.actions = actions
        document = model.document
        tool = model.tool
        selectedID = model.selectedID
    }

    func makeNSView(context: Context) -> EditorCanvasView { EditorCanvasView(model: model, actions: actions) }
    func updateNSView(_ view: EditorCanvasView, context: Context) { view.refresh() }
}

@MainActor
struct EditorActions {
    let save: () -> Void
    let copy: () -> Void
}

final class EditorCanvasView: NSView, NSTextViewDelegate {
    private enum Drag {
        case creating(CGPoint)
        case moving(Annotation, from: CGPoint)
        case resizing(Annotation, Int)
        case cropCreating(CGPoint, previous: CGRect?)
        case cropMoving(CGRect, from: CGPoint)
        case cropResizing(Annotation, Int)
    }

    private let model: EditorModel
    private let actions: EditorActions
    private var drag: Drag?
    private var textView: InlineTextView?
    private var isNewText = false
    /// Pergeseran vertikal untuk gambar panjang, dalam titik layar.
    private var pan: CGFloat = 0
    private var cache: (document: EditorDocument, hidden: UUID?, image: CGImage)?

    init(model: EditorModel, actions: EditorActions) {
        self.model = model
        self.actions = actions
        super.init(frame: .zero)
        model.finishText = { [weak self] in self?.endText() }
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(L("Kanvas gambar"))
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func viewDidMoveToWindow() { window?.makeFirstResponder(self) }
    override func setFrameSize(_ size: NSSize) { super.setFrameSize(size); refresh() }

    func refresh() {
        layoutText()
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    // MARK: Koordinat

    private var imageSize: CGSize { CGSize(width: model.base.width, height: model.base.height) }
    /// Titik layar per piksel gambar. Tidak pernah lebih besar dari ukuran asli.
    private var zoom: CGFloat {
        let room = CGSize(width: max(50, bounds.width - 80), height: max(50, bounds.height - 60 - 96))
        let width = min(room.width / imageSize.width, 1 / model.document.unit)
        // Hasil scroll dimuat selebar kanvas dan digeser; jika dimuat utuh, isinya terlalu kecil untuk diedit.
        return isTall ? width : min(width, room.height / imageSize.height)
    }
    private var isTall: Bool { PreviewLayout.isTall(imageSize) }
    /// Ruang di antara toolbar atas dan bawah.
    private var stage: CGRect { CGRect(x: 0, y: 30, width: bounds.width, height: max(50, bounds.height - 126)) }
    private var maxPan: CGFloat { isTall ? max(0, imageSize.height * zoom - stage.height) : 0 }

    override func scrollWheel(with event: NSEvent) {
        guard maxPan > 0 else { super.scrollWheel(with: event); return }
        let step = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 12
        pan = min(max(0, pan - step), maxPan)
        refresh()
    }
    private var origin: CGPoint {
        if maxPan > 0 { return CGPoint(x: ((bounds.width - imageSize.width * zoom) / 2).rounded(), y: (stage.minY - min(pan, maxPan)).rounded()) }
        return CGPoint(x: ((bounds.width - imageSize.width * zoom) / 2).rounded(), y: (30 + (bounds.height - 126 - imageSize.height * zoom) / 2).rounded())
    }
    private var imageFrame: CGRect { CGRect(origin: origin, size: CGSize(width: imageSize.width * zoom, height: imageSize.height * zoom)) }
    func toImage(_ p: CGPoint) -> CGPoint { CGPoint(x: (p.x - origin.x) / zoom, y: (p.y - origin.y) / zoom) }
    func toView(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * zoom + origin.x, y: p.y * zoom + origin.y) }
    private func toView(_ r: CGRect) -> CGRect { CGRect(origin: toView(r.origin), size: CGSize(width: r.width * zoom, height: r.height * zoom)) }

    // MARK: Gambar

    private func preview() -> CGImage? {
        if let cache, cache.document == model.document, cache.hidden == model.editingID { return cache.image }
        // Crop tidak memengaruhi isi, jadi tidak perlu render ulang.
        if let cache, cache.document.annotations == model.document.annotations, cache.hidden == model.editingID { return cache.image }
        guard let image = try? EditorRenderer.render(model.base, document: model.document, hiding: model.editingID) else { return nil }
        cache = (model.document, model.editingID, image)
        return image
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, let image = preview() else { return }
        let frame = imageFrame
        if maxPan > 0 { context.clip(to: stage) }
        context.saveGState()
        context.interpolationQuality = .high
        context.translateBy(x: frame.minX, y: frame.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(image, in: CGRect(origin: .zero, size: frame.size))
        context.restoreGState()

        if let crop = model.document.crop {
            let hole = toView(crop), dim = NSBezierPath(rect: frame)
            dim.append(NSBezierPath(rect: hole))
            dim.windingRule = .evenOdd
            NSColor.black.withAlphaComponent(0.6).setFill()
            dim.fill()
            if model.tool == .crop {
                Theme.accent.setStroke()
                let border = NSBezierPath(rect: hole)
                border.lineWidth = 2
                border.stroke()
                cropBox(crop).handles.forEach { drawHandle(toView($0)) }
            }
        }
        guard let item = model.selected, model.editingID == nil else { return }
        if item.handles.count != 2 {
            let outline = NSBezierPath(rect: toView(item.bounds(unit: model.document.unit)).insetBy(dx: -4, dy: -4))
            outline.lineWidth = 1
            outline.setLineDash([4, 3], count: 2, phase: 0)
            Theme.accent.setStroke()
            outline.stroke()
        }
        item.handles.forEach { drawHandle(toView($0)) }
    }

    private func drawHandle(_ p: CGPoint) {
        let dot = NSBezierPath(ovalIn: CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7))
        NSColor.white.setFill()
        dot.fill()
        Theme.accent.setStroke()
        dot.lineWidth = 1.5
        dot.stroke()
    }

    override func resetCursorRects() {
        let cursor: NSCursor
        switch model.tool {
        case .select: cursor = .arrow
        case .text: cursor = .iBeam
        default: cursor = .crosshair
        }
        addCursorRect(maxPan > 0 ? imageFrame.intersection(stage) : imageFrame, cursor: cursor)
    }

    // MARK: Mouse

    private func cropBox(_ r: CGRect) -> Annotation {
        Annotation(kind: .rect, start: r.origin, end: CGPoint(x: r.maxX, y: r.maxY), color: .yellow, width: 1)
    }
    private func handleIndex(_ item: Annotation, near p: CGPoint) -> Int? {
        item.handles.firstIndex { let h = toView($0); return hypot(h.x - p.x, h.y - p.y) <= 10 }
    }
    private func clamp(_ p: CGPoint) -> CGPoint { CGPoint(x: min(max(0, p.x), imageSize.width), y: min(max(0, p.y), imageSize.height)) }

    override func mouseDown(with event: NSEvent) {
        let wasEditing = model.editingID != nil
        endText()
        window?.makeFirstResponder(self)
        let view = convert(event.locationInWindow, from: nil), p = toImage(view)
        let tolerance = 6 / zoom

        if model.tool == .crop {
            if let crop = model.document.crop {
                if let i = handleIndex(cropBox(crop), near: view) { drag = .cropResizing(cropBox(crop), i); return }
                if crop.contains(p) { drag = .cropMoving(crop, from: p); return }
            }
            drag = .cropCreating(clamp(p), previous: model.document.crop)
            return
        }
        if let item = model.selected, let i = handleIndex(item, near: view) { drag = .resizing(item, i); return }

        switch model.tool {
        case .select:
            let hit = model.document.hit(p, tolerance: tolerance)
            model.selectedID = hit?.id
            if let hit {
                if event.clickCount == 2, hit.kind == .text { beginText(hit, isNew: false) } else { drag = .moving(hit, from: p) }
            }
        case .text:
            if let hit = model.document.hit(p, tolerance: tolerance), hit.kind == .text { beginText(hit, isNew: false); return }
            // Klik di luar kotak ketik hanya menutupnya.
            guard !wasEditing else { return }
            var item = model.make(.text, at: p)
            item.start.y -= Annotation.lineHeight(size: item.fontSize(model.document.unit)) / 2
            model.document.annotations.append(item)
            beginText(item, isNew: true)
        case .step:
            let item = model.make(.step, at: p)
            model.document.annotations.append(item)
            model.selectedID = item.id
            drag = .moving(item, from: p)
        default:
            model.selectedID = nil
            drag = .creating(p)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let drag else { return }
        let p = toImage(convert(event.locationInWindow, from: nil)), shift = event.modifierFlags.contains(.shift)
        switch drag {
        case .creating(let start):
            guard let kind = model.tool.kind else { return }
            let end = shift ? Annotation.constrain(p, from: start, kind: kind) : p
            if var item = model.selected { item.end = end; model.update(item) } else if hypot(end.x - start.x, end.y - start.y) * zoom >= 4 {
                var item = model.make(kind, at: start)
                item.end = end
                model.document.annotations.append(item)
                model.selectedID = item.id
            }
        case .moving(let item, let from):
            model.update(item.moved(dx: p.x - from.x, dy: p.y - from.y))
        case .resizing(let item, let i):
            let fixed = item.handles[item.handles.count == 2 ? 1 - i : (i + 2) % 4]
            model.update(item.resized(handle: i, to: shift ? Annotation.constrain(p, from: fixed, kind: item.kind) : p))
        case .cropCreating(let start, _):
            let end = clamp(p)
            model.document.crop = CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(start.x - end.x), height: abs(start.y - end.y)).integral
        case .cropMoving(let rect, let from):
            let x = min(max(0, rect.minX + p.x - from.x), imageSize.width - rect.width), y = min(max(0, rect.minY + p.y - from.y), imageSize.height - rect.height)
            model.document.crop = CGRect(x: x.rounded(), y: y.rounded(), width: rect.width, height: rect.height)
        case .cropResizing(let box, let i):
            let r = box.resized(handle: i, to: clamp(p)).rect.integral
            if r.width * zoom >= 8, r.height * zoom >= 8 { model.document.crop = r }
        }
    }

    override func mouseUp(with event: NSEvent) {
        if case .cropCreating(_, let previous)? = drag, let crop = model.document.crop, min(crop.width, crop.height) * zoom < 8 { model.document.crop = previous }
        if drag != nil { model.commit() }
        drag = nil
    }

    // MARK: Keyboard

    override func keyDown(with event: NSEvent) {
        let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
        switch event.keyCode {
        case 51, 117: model.deleteSelected()
        case 53: model.selectedID = nil
        case 123: model.nudge(dx: -step, dy: 0)
        case 124: model.nudge(dx: step, dy: 0)
        case 125: model.nudge(dx: 0, dy: step)
        case 126: model.nudge(dx: 0, dy: -step)
        case 36 where model.selected?.kind == .text: if let item = model.selected { beginText(item, isNew: false) }
        default:
            let key = event.charactersIgnoringModifiers?.lowercased()
            if event.modifierFlags.isDisjoint(with: [.command, .control, .option]), let tool = EditorTool.allCases.first(where: { $0.key == key }) {
                model.tool = tool
            } else {
                super.keyDown(with: event)
            }
        }
    }

    // Dipanggil dari menu Edit lewat responder chain.
    @objc func undo(_ sender: Any?) { model.undo() }
    @objc func redo(_ sender: Any?) { model.redo() }
    @objc func copy(_ sender: Any?) { actions.copy() }
    @objc func saveDocument(_ sender: Any?) { actions.save() }

    // MARK: Teks

    private func beginText(_ item: Annotation, isNew: Bool) {
        let view = InlineTextView.make()
        view.string = item.text
        view.delegate = self
        view.onEscape = { [weak self] in self?.endText() }
        textView = view
        isNewText = isNew
        model.selectedID = item.id
        model.editingID = item.id
        addSubview(view)
        layoutText()
        window?.makeFirstResponder(view)
        view.setSelectedRange(NSRange(location: 0, length: (item.text as NSString).length))
    }

    private func layoutText() {
        guard let textView, let item = model.selected, item.id == model.editingID else { return }
        let size = item.fontSize(model.document.unit), height = Annotation.lineHeight(size: size) * zoom
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = height
        style.maximumLineHeight = height
        let color = NSColor(cgColor: item.color.cg()) ?? .white
        let attributes: [NSAttributedString.Key: Any] = [.font: Annotation.font(size: size * zoom) as NSFont, .foregroundColor: color, .paragraphStyle: style]
        textView.typingAttributes = attributes
        textView.textStorage?.setAttributes(attributes, range: NSRange(location: 0, length: (textView.string as NSString).length))
        textView.insertionPointColor = Theme.accent
        var measured = item
        measured.text = textView.string
        let box = toView(measured.bounds(unit: model.document.unit))
        textView.frame = CGRect(x: box.minX, y: box.minY, width: box.width + height, height: box.height)
    }

    func textDidChange(_ notification: Notification) { layoutText() }

    private func endText() {
        guard let view = textView, let id = model.editingID else { return }
        textView = nil
        model.editingID = nil
        if view.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            model.document.annotations.removeAll { $0.id == id }
            model.selectedID = nil
        } else if var item = model.document.annotations.first(where: { $0.id == id }) {
            item.text = view.string
            model.update(item)
        }
        model.commit()
        view.removeFromSuperview()
        window?.makeFirstResponder(self)
        needsDisplay = true
    }
}

final class InlineTextView: NSTextView {
    var onEscape: () -> Void = {}

    /// init(frame:) bawaan dipakai supaya text storage dimiliki view ini.
    static func make() -> InlineTextView {
        let view = InlineTextView(frame: .zero)
        view.configure()
        return view
    }

    private func configure() {
        textContainer?.widthTracksTextView = false
        textContainer?.size = CGSize(width: 1e6, height: 1e6)
        textContainer?.lineFragmentPadding = 0
        textContainerInset = .zero
        drawsBackground = false
        isRichText = false
        allowsUndo = true
        isVerticallyResizable = false
        isHorizontallyResizable = false
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isAutomaticTextReplacementEnabled = false
        setAccessibilityLabel(L("Teks anotasi"))
    }

    /// Color picker mengirim ini ke kotak ketik; warna sudah diatur lewat EditorModel.
    override func changeColor(_ sender: Any?) {}

    override func cancelOperation(_ sender: Any?) { onEscape() }
}
