import CoreGraphics
import CoreText
import Foundation

public struct InkColor: Hashable, Sendable {
    public let red, green, blue: CGFloat
    public init(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) { self.red = red; self.green = green; self.blue = blue }
    public static let red = InkColor(0.898, 0.282, 0.18)
    public static let yellow = InkColor(1, 0.698, 0.141)
    public static let blue = InkColor(0.239, 0.545, 1)
    public static let white = InkColor(1, 1, 1)
    public static let black = InkColor(0, 0, 0)

    public func cg(alpha: CGFloat = 1) -> CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }
    /// Warna tulisan yang terbaca di atas warna ini.
    var contrast: InkColor { 0.299 * red + 0.587 * green + 0.114 * blue > 0.6 ? .black : .white }
}

/// Semua koordinat dalam piksel gambar, (0,0) di kiri atas.
public struct Annotation: Identifiable, Equatable, Sendable {
    public enum Kind: CaseIterable, Sendable {
        case arrow, line, rect, ellipse, text, highlight, step, blur, redact
    }

    public let id: UUID
    public let kind: Kind
    public var start: CGPoint
    public var end: CGPoint
    public var color: InkColor
    /// Ketebalan 1 sampai 10; dikalikan skala gambar saat digambar.
    public var width: CGFloat
    public var text: String

    public init(id: UUID = UUID(), kind: Kind, start: CGPoint, end: CGPoint, color: InkColor, width: CGFloat, text: String = "") {
        self.id = id; self.kind = kind; self.start = start; self.end = end
        self.color = color; self.width = width; self.text = text
    }

    public var rect: CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(start.x - end.x), height: abs(start.y - end.y))
    }

    public func moved(dx: CGFloat, dy: CGFloat) -> Annotation {
        var copy = self
        copy.start.x += dx; copy.start.y += dy; copy.end.x += dx; copy.end.y += dy
        return copy
    }

    /// Titik tarik: dua ujung untuk garis, empat sudut untuk bentuk, kosong untuk teks dan nomor.
    public var handles: [CGPoint] {
        switch kind {
        case .arrow, .line: return [start, end]
        case .rect, .ellipse, .highlight, .blur, .redact:
            return [start, CGPoint(x: end.x, y: start.y), end, CGPoint(x: start.x, y: end.y)]
        case .text, .step: return []
        }
    }

    public func resized(handle: Int, to p: CGPoint) -> Annotation {
        var copy = self
        if kind == .arrow || kind == .line {
            if handle == 0 { copy.start = p } else { copy.end = p }
            return copy
        }
        if handle == 0 || handle == 3 { copy.start.x = p.x } else { copy.end.x = p.x }
        if handle == 0 || handle == 1 { copy.start.y = p.y } else { copy.end.y = p.y }
        return copy
    }

    /// Shift ditahan: bentuk jadi persegi, garis menempel ke kelipatan 45 derajat.
    public static func constrain(_ p: CGPoint, from a: CGPoint, kind: Kind) -> CGPoint {
        let dx = p.x - a.x, dy = p.y - a.y
        if kind == .arrow || kind == .line {
            let angle = (atan2(dy, dx) / (.pi / 4)).rounded() * (.pi / 4), length = hypot(dx, dy)
            return CGPoint(x: a.x + cos(angle) * length, y: a.y + sin(angle) * length)
        }
        let side = max(abs(dx), abs(dy))
        return CGPoint(x: a.x + (dx < 0 ? -side : side), y: a.y + (dy < 0 ? -side : side))
    }

    // MARK: Ukuran turunan

    public func stroke(_ unit: CGFloat) -> CGFloat { width * unit }
    public func fontSize(_ unit: CGFloat) -> CGFloat { (10 + width * 3) * unit }
    func stepRadius(_ unit: CGFloat) -> CGFloat { (8 + width * 2) * unit }

    public static func font(size: CGFloat) -> CTFont {
        CTFontCreateUIFontForLanguage(.emphasizedSystem, size, nil) ?? CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
    }

    static func line(_ text: String, size: CGFloat, color: InkColor) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font(size: size),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color.cg()
        ]))
    }

    public static func lineHeight(size: CGFloat) -> CGFloat {
        let f = font(size: size)
        return ceil(CTFontGetAscent(f) + CTFontGetDescent(f) + CTFontGetLeading(f))
    }

    var lines: [String] { text.components(separatedBy: "\n") }

    /// Area yang ditempati, untuk pilih dan bingkai seleksi.
    public func bounds(unit: CGFloat) -> CGRect {
        switch kind {
        case .text:
            let size = fontSize(unit)
            let width = lines.map { CTLineGetTypographicBounds(Self.line($0, size: size, color: color), nil, nil, nil) }.max() ?? 0
            return CGRect(x: start.x, y: start.y, width: max(ceil(width), size / 2), height: Self.lineHeight(size: size) * CGFloat(lines.count))
        case .step:
            let r = stepRadius(unit)
            return CGRect(x: start.x - r, y: start.y - r, width: r * 2, height: r * 2)
        default: return rect
        }
    }

    /// `strict` hanya mengenai garis tepi untuk bentuk yang tengahnya kosong.
    func contains(_ p: CGPoint, tolerance: CGFloat, unit: CGFloat, strict: Bool) -> Bool {
        let reach = tolerance + stroke(unit) / 2
        switch kind {
        case .arrow, .line:
            let dx = end.x - start.x, dy = end.y - start.y, length = dx * dx + dy * dy
            let t = length == 0 ? 0 : max(0, min(1, ((p.x - start.x) * dx + (p.y - start.y) * dy) / length))
            return hypot(p.x - start.x - t * dx, p.y - start.y - t * dy) <= reach
        case .rect, .ellipse:
            guard rect.insetBy(dx: -reach, dy: -reach).contains(p) else { return false }
            if !strict { return true }
            if kind == .rect { return !rect.insetBy(dx: reach, dy: reach).contains(p) }
            let inner = rect.insetBy(dx: reach, dy: reach)
            guard !inner.isNull, inner.width > 0, inner.height > 0 else { return true }
            return pow((p.x - inner.midX) / (inner.width / 2), 2) + pow((p.y - inner.midY) / (inner.height / 2), 2) > 1
        default: return bounds(unit: unit).insetBy(dx: -tolerance, dy: -tolerance).contains(p)
        }
    }
}

public struct EditorDocument: Equatable, Sendable {
    public var annotations: [Annotation]
    public var crop: CGRect?
    /// Piksel per titik, supaya tebal garis sama di layar Retina dan non-Retina.
    public let unit: CGFloat

    public init(annotations: [Annotation] = [], crop: CGRect? = nil, unit: CGFloat) {
        self.annotations = annotations; self.crop = crop; self.unit = unit
    }

    public var hidesData: Bool { annotations.contains { $0.kind == .blur || $0.kind == .redact } }

    public func stepNumber(_ id: UUID) -> Int {
        (annotations.filter { $0.kind == .step }.firstIndex { $0.id == id } ?? 0) + 1
    }

    /// Objek teratas di titik ini. Isi kotak kosong hanya dipilih jika tidak ada objek lain.
    public func hit(_ p: CGPoint, tolerance: CGFloat) -> Annotation? {
        annotations.last { $0.contains(p, tolerance: tolerance, unit: unit, strict: true) }
            ?? annotations.last { $0.contains(p, tolerance: tolerance, unit: unit, strict: false) }
    }
}

public struct EditHistory: Sendable {
    private var past: [EditorDocument] = []
    private var future: [EditorDocument] = []
    public private(set) var present: EditorDocument

    public init(_ document: EditorDocument) { present = document }
    public var canUndo: Bool { !past.isEmpty }
    public var canRedo: Bool { !future.isEmpty }

    public mutating func commit(_ document: EditorDocument) {
        guard document != present else { return }
        past.append(present)
        present = document
        future = []
    }

    public mutating func undo() -> EditorDocument? {
        guard let last = past.popLast() else { return nil }
        future.append(present)
        present = last
        return last
    }

    public mutating func redo() -> EditorDocument? {
        guard let next = future.popLast() else { return nil }
        past.append(present)
        present = next
        return next
    }
}
