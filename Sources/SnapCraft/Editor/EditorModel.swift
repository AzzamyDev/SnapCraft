import AppKit
import SnapCore

enum EditorTool: CaseIterable {
    case select, arrow, line, rect, ellipse, text, highlight, step, blur, redact, crop

    var title: String {
        switch self {
        case .select: return L("Pilih")
        case .arrow: return L("Panah")
        case .line: return L("Garis")
        case .rect: return L("Kotak")
        case .ellipse: return L("Elips")
        case .text: return L("Teks")
        case .highlight: return L("Stabilo")
        case .step: return L("Nomor")
        case .blur: return "Blur"
        case .redact: return L("Tutup")
        case .crop: return L("Potong")
        }
    }

    var symbol: String {
        switch self {
        case .select: return "cursorarrow"
        case .arrow: return "arrow.up.right"
        case .line: return "line.diagonal"
        case .rect: return "rectangle"
        case .ellipse: return "oval"
        case .text: return "textformat"
        case .highlight: return "highlighter"
        case .step: return "1.circle"
        case .blur: return "checkerboard.rectangle"
        case .redact: return "rectangle.fill"
        case .crop: return "crop"
        }
    }

    var key: String {
        switch self {
        case .select: return "v"
        case .arrow: return "a"
        case .line: return "l"
        case .rect: return "r"
        case .ellipse: return "o"
        case .text: return "t"
        case .highlight: return "h"
        case .step: return "n"
        case .blur: return "b"
        case .redact: return "x"
        case .crop: return "c"
        }
    }

    var help: String {
        let extra: String
        switch self {
        case .blur: extra = L(". Untuk data rahasia, Tutup lebih aman")
        case .redact: extra = L(" data rahasia dengan blok solid")
        default: extra = ""
        }
        return "\(title)\(extra) (\(key.uppercased()))"
    }

    var kind: Annotation.Kind? {
        switch self {
        case .select, .crop: return nil
        case .arrow: return .arrow
        case .line: return .line
        case .rect: return .rect
        case .ellipse: return .ellipse
        case .text: return .text
        case .highlight: return .highlight
        case .step: return .step
        case .blur: return .blur
        case .redact: return .redact
        }
    }
}

@MainActor @Observable
final class EditorModel {
    @ObservationIgnored let base: CGImage
    private(set) var history: EditHistory
    /// Keadaan yang terlihat; bisa mendahului history selama drag.
    var document: EditorDocument
    var tool = EditorTool.arrow { didSet { if tool != oldValue { finishText(); if tool != .select { selectedID = nil } } } }
    var selectedID: UUID?
    var editingID: UUID?
    private(set) var justCopied = false
    private var saved: EditorDocument
    @ObservationIgnored private var pendingCommit: Task<Void, Never>?
    private var inkColor = InkColor.red
    private var highlightColor = InkColor.yellow
    private var redactColor = InkColor.black
    private var defaultWidth: CGFloat = 4
    /// Diisi kanvas: tutup kotak ketik dan masukkan teksnya ke dokumen.
    @ObservationIgnored var finishText: () -> Void = {}

    /// Nama warna diterjemahkan saat ditampilkan.
    static let swatches: [(InkColor, String)] = [(.red, "Merah"), (.yellow, "Kuning"), (.blue, "Biru"), (.white, "Putih"), (.black, "Hitam")]

    init(base: CGImage, unit: CGFloat) {
        self.base = base
        let empty = EditorDocument(unit: unit)
        document = empty
        saved = empty
        history = EditHistory(empty)
    }

    var selected: Annotation? { document.annotations.first { $0.id == selectedID } }
    var isDirty: Bool { document != saved }
    func markSaved() { saved = document }

    // MARK: Perubahan

    func update(_ item: Annotation) {
        guard let i = document.annotations.firstIndex(where: { $0.id == item.id }) else { return }
        document.annotations[i] = item
    }

    func commit() {
        pendingCommit?.cancel()
        pendingCommit = nil
        history.commit(document)
    }

    /// Warna yang masih digeser di color picker disimpan dulu sebagai satu langkah.
    private func flush() { if pendingCommit != nil { commit() } }

    func undo() { finishText(); flush(); if let d = history.undo() { restore(d) } }
    func redo() { finishText(); flush(); if let d = history.redo() { restore(d) } }
    private func restore(_ d: EditorDocument) {
        document = d
        if selected == nil { selectedID = nil }
    }

    func deleteSelected() {
        guard let selectedID else { return }
        document.annotations.removeAll { $0.id == selectedID }
        self.selectedID = nil
        commit()
    }

    func nudge(dx: CGFloat, dy: CGFloat) {
        guard let selected else { return }
        update(selected.moved(dx: dx * document.unit, dy: dy * document.unit))
        commit()
    }

    func clearCrop() { document.crop = nil; commit() }

    func flashCopied() {
        justCopied = true
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            justCopied = false
        }
    }

    // MARK: Gaya

    private var styledKind: Annotation.Kind? { selected?.kind ?? tool.kind }
    var hasColor: Bool { styledKind.map { $0 != .blur } ?? false }
    var hasWidth: Bool { styledKind.map { ![.blur, .redact, .highlight].contains($0) } ?? false }

    func defaultColor(_ kind: Annotation.Kind) -> InkColor {
        switch kind {
        case .highlight: return highlightColor
        case .redact: return redactColor
        default: return inkColor
        }
    }

    var color: InkColor {
        get { selected?.color ?? styledKind.map(defaultColor) ?? inkColor }
        set {
            applyColor(newValue)
            if editingID == nil, selected != nil { commit() }
        }
    }

    private(set) var customColor = CustomColor.last
    var usesCustomColor: Bool { !Self.swatches.contains { $0.0 == color } }

    /// Dipanggil terus-menerus selama warna digeser, jadi commit ditunda sampai berhenti.
    func pickCustom(_ new: InkColor) {
        customColor = new
        CustomColor.last = new
        applyColor(new)
        guard editingID == nil, selected != nil else { return }
        pendingCommit?.cancel()
        pendingCommit = Task {
            try? await Task.sleep(for: .seconds(0.4))
            if !Task.isCancelled { commit() }
        }
    }

    func openColorPicker() {
        if let customColor { color = customColor }
        CustomColor.shared.open(for: self)
    }

    private func applyColor(_ new: InkColor) {
        switch styledKind {
        case .highlight: highlightColor = new
        case .redact: redactColor = new
        default: inkColor = new
        }
        guard var item = selected else { return }
        item.color = new
        update(item)
    }

    /// Commit dilakukan saat slider dilepas, supaya satu geseran = satu langkah undo.
    var width: CGFloat {
        get { selected?.width ?? defaultWidth }
        set {
            defaultWidth = newValue
            guard var item = selected else { return }
            item.width = newValue
            update(item)
        }
    }

    func make(_ kind: Annotation.Kind, at p: CGPoint) -> Annotation {
        Annotation(kind: kind, start: p, end: p, color: defaultColor(kind), width: defaultWidth)
    }

    func flattened() throws -> CapturedImage {
        finishText()
        let image = try EditorRenderer.flatten(base, document: document)
        return CapturedImage(png: try ScreenCapturer.encode(image, scale: document.unit), width: image.width, height: image.height)
    }
}
