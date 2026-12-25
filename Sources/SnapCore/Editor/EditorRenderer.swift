import CoreGraphics
import CoreImage
import CoreText
import Foundation

public enum EditorError: LocalizedError {
    case renderFailed
    public var errorDescription: String? { L("Gambar gagal dirender.") }
}

/// Preview dan ekspor memakai kode yang sama. Hasilnya bitmap baru: tidak ada layer, objek, atau metadata asli.
public enum EditorRenderer {
    private static let ci = CIContext(options: [.cacheIntermediates: false])

    /// Hasil akhir untuk disimpan atau disalin.
    public static func flatten(_ base: CGImage, document: EditorDocument) throws -> CGImage {
        let full = try render(base, document: document)
        guard let crop = document.crop else { return full }
        let area = crop.integral.intersection(CGRect(x: 0, y: 0, width: full.width, height: full.height))
        guard !area.isNull, area.width >= 1, area.height >= 1, let context = context(width: Int(area.width), height: Int(area.height), like: base) else { throw EditorError.renderFailed }
        // cropping(to:) masih memegang bitmap penuh, jadi digambar ulang ke bitmap seukuran potongan.
        context.draw(full, in: CGRect(x: -area.minX, y: area.maxY - CGFloat(full.height), width: CGFloat(full.width), height: CGFloat(full.height)))
        guard let image = context.makeImage() else { throw EditorError.renderFailed }
        return image
    }

    /// Gambar penuh tanpa crop. `hiding` dipakai saat sebuah teks sedang diketik.
    public static func render(_ base: CGImage, document: EditorDocument, hiding hidden: UUID? = nil) throws -> CGImage {
        guard let context = context(width: base.width, height: base.height, like: base) else { throw EditorError.renderFailed }
        let bounds = CGRect(x: 0, y: 0, width: base.width, height: base.height)
        context.setBlendMode(.copy)
        context.draw(base, in: bounds)
        context.setBlendMode(.normal)
        // Mulai di sini (0,0) ada di kiri atas.
        context.translateBy(x: 0, y: bounds.height)
        context.scaleBy(x: 1, y: -1)
        for item in document.annotations where item.id != hidden { draw(item, document: document, in: context, bounds: bounds) }
        guard let image = context.makeImage() else { throw EditorError.renderFailed }
        return image
    }

    private static func context(width: Int, height: Int, like base: CGImage) -> CGContext? {
        let space = base.colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        return CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    private static func draw(_ a: Annotation, document: EditorDocument, in c: CGContext, bounds: CGRect) {
        let unit = document.unit, stroke = a.stroke(unit)
        c.saveGState()
        defer { c.restoreGState() }
        c.setStrokeColor(a.color.cg())
        c.setFillColor(a.color.cg())
        c.setLineWidth(stroke)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        switch a.kind {
        case .line:
            c.strokeLineSegments(between: [a.start, a.end])
        case .arrow:
            let angle = atan2(a.end.y - a.start.y, a.end.x - a.start.x), length = max(12 * unit, stroke * 4)
            func wing(_ turn: CGFloat) -> CGPoint { CGPoint(x: a.end.x - cos(angle + turn) * length, y: a.end.y - sin(angle + turn) * length) }
            c.move(to: a.start); c.addLine(to: a.end)
            c.move(to: wing(0.55)); c.addLine(to: a.end); c.addLine(to: wing(-0.55))
            c.strokePath()
        case .rect:
            let radius = min(6 * unit, a.rect.width / 2, a.rect.height / 2)
            c.addPath(CGPath(roundedRect: a.rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            c.strokePath()
        case .ellipse:
            c.strokeEllipse(in: a.rect)
        case .highlight:
            c.setBlendMode(.multiply)
            c.setFillColor(a.color.cg(alpha: 0.5))
            c.fill(a.rect)
        case .text:
            let size = a.fontSize(unit), height = Annotation.lineHeight(size: size), ascent = CTFontGetAscent(Annotation.font(size: size))
            for (i, text) in a.lines.enumerated() {
                draw(Annotation.line(text, size: size, color: a.color), at: CGPoint(x: a.start.x, y: a.start.y + CGFloat(i) * height + ascent), in: c)
            }
        case .step:
            let circle = a.bounds(unit: unit)
            c.fillEllipse(in: circle)
            let line = Annotation.line("\(document.stepNumber(a.id))", size: circle.height * 0.55, color: a.color.contrast)
            let box = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            draw(line, at: CGPoint(x: circle.midX - box.midX, y: circle.midY + box.midY), in: c)
        case .redact:
            cover(a.rect.integral, color: a.color, in: c)
        case .blur:
            let area = a.rect.integral.intersection(bounds)
            guard !area.isNull, area.width >= 1, area.height >= 1 else { return }
            guard let image = c.makeImage(), let hidden = obscure(image, area: area, unit: unit) else {
                // Lebih aman menutup total daripada membiarkan data terlihat.
                cover(area, color: .black, in: c)
                return
            }
            c.setBlendMode(.copy)
            c.interpolationQuality = .none
            c.translateBy(x: area.minX, y: area.maxY)
            c.scaleBy(x: 1, y: -1)
            c.draw(hidden, in: CGRect(origin: .zero, size: area.size))
        }
    }

    private static func draw(_ line: CTLine, at baseline: CGPoint, in c: CGContext) {
        c.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        c.textPosition = baseline
        CTLineDraw(line, c)
    }

    private static func cover(_ area: CGRect, color: InkColor, in c: CGContext) {
        c.setShouldAntialias(false)
        c.setBlendMode(.copy)
        c.setFillColor(color.cg())
        c.fill(area)
    }

    /// Rata-rata per blok besar dulu, baru diperhalus. Blur biasa saja masih bisa dibalik.
    private static func obscure(_ image: CGImage, area: CGRect, unit: CGFloat) -> CGImage? {
        guard let part = image.cropping(to: area) else { return nil }
        let block = max(20 * unit, min(area.width, area.height) / 3).rounded()
        let columns = max(1, Int((area.width / block).rounded())), rows = max(1, Int((area.height / block).rounded()))
        guard let small = average(part, columns: columns, rows: rows) else { return nil }
        let extent = CGRect(origin: .zero, size: area.size)
        let smooth = CIImage(cgImage: small)
            .samplingNearest()
            .transformed(by: CGAffineTransform(scaleX: area.width / CGFloat(columns), y: area.height / CGFloat(rows)))
            .clampedToExtent()
            .applyingGaussianBlur(sigma: block * 0.45)
            .cropped(to: extent)
        return ci.createCGImage(smooth, from: extent, format: .RGBA8, colorSpace: small.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!)
    }

    /// Rata-rata sesungguhnya tiap blok, supaya detail di dalam blok benar-benar hilang.
    private static func average(_ image: CGImage, columns: Int, rows: Int) -> CGImage? {
        let w = image.width, h = image.height
        guard let source = context(width: w, height: h, like: image), let target = context(width: columns, height: rows, like: image) else { return nil }
        source.setBlendMode(.copy)
        source.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let from = source.data?.assumingMemoryBound(to: UInt8.self), let to = target.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        for row in 0..<rows {
            let y0 = row * h / rows, y1 = max(y0 + 1, (row + 1) * h / rows)
            for column in 0..<columns {
                let x0 = column * w / columns, x1 = max(x0 + 1, (column + 1) * w / columns)
                var sum = (0, 0, 0, 0)
                for y in y0..<y1 {
                    let line = from + y * source.bytesPerRow
                    for x in x0..<x1 {
                        let p = line + x * 4
                        sum.0 += Int(p[0]); sum.1 += Int(p[1]); sum.2 += Int(p[2]); sum.3 += Int(p[3])
                    }
                }
                let n = (y1 - y0) * (x1 - x0), out = to + row * target.bytesPerRow + column * 4
                out[0] = UInt8(sum.0 / n); out[1] = UInt8(sum.1 / n); out[2] = UInt8(sum.2 / n); out[3] = UInt8(sum.3 / n)
            }
        }
        return target.makeImage()
    }
}
