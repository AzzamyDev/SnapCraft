import CoreGraphics
import XCTest
@testable import SnapCore

final class EditorTests: XCTestCase {
    // MARK: Alat bantu

    /// Latar putih dengan "rahasia" berupa garis vertikal merah/hijau 4 px di dalam `secret`.
    let secret = CGRect(x: 40, y: 30, width: 120, height: 40)
    func base(_ w: Int = 200, _ h: Int = 100, flip: Bool = false) -> CGImage {
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for (i, x) in stride(from: Int(secret.minX), to: Int(secret.maxX), by: 4).enumerated() {
            let red = (i % 2 == 0) != flip
            c.setFillColor(CGColor(srgbRed: red ? 1 : 0, green: red ? 0 : 1, blue: 0, alpha: 1))
            c.fill(CGRect(x: x, y: h - Int(secret.maxY), width: 4, height: Int(secret.height)))
        }
        return c.makeImage()!
    }
    /// Piksel dengan (0,0) di kiri atas.
    func pixels(_ image: CGImage) -> (Int, Int) -> [Int] {
        let w = image.width, h = image.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        data.withUnsafeMutableBytes { raw in
            CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                .draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return { x, y in (0..<4).map { Int(data[(y * w + x) * 4 + $0]) } }
    }
    func item(_ kind: Annotation.Kind, _ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat), color: InkColor = .black, text: String = "") -> Annotation {
        Annotation(kind: kind, start: CGPoint(x: a.0, y: a.1), end: CGPoint(x: b.0, y: b.1), color: color, width: 4, text: text)
    }
    func doc(_ items: [Annotation], crop: CGRect? = nil) -> EditorDocument { EditorDocument(annotations: items, crop: crop, unit: 1) }

    // MARK: Flatten sensor

    func testSolidBlockLeavesNoOriginalPixel() throws {
        // Koordinat pecahan harus melebar keluar, bukan menyisakan tepi.
        let out = try EditorRenderer.flatten(base(), document: doc([item(.redact, (40.4, 30.4), (159.6, 69.6))]))
        let p = pixels(out)
        for x in 40..<160 { for y in 30..<70 { XCTAssertEqual(p(x, y), [0, 0, 0, 255], "\(x),\(y)") } }
        XCTAssertEqual(p(39, 50), [255, 255, 255, 255])
        XCTAssertEqual(p(100, 29), [255, 255, 255, 255])
    }

    func testBlockIsOpaqueEvenOverTransparentAreasAndAnyColor() throws {
        let p = pixels(try EditorRenderer.flatten(base(), document: doc([item(.redact, (160, 70), (40, 30), color: .white)])))
        XCTAssertEqual(p(41, 31), [255, 255, 255, 255])
        XCTAssertEqual(p(100, 50), [255, 255, 255, 255])
    }

    func testBlurDestroysDetailIncludingEdges() throws {
        let blur = doc([item(.blur, (40, 30), (160, 70))])
        let p = pixels(try EditorRenderer.flatten(base(), document: blur)), q = pixels(try EditorRenderer.flatten(base(flip: true), document: blur))
        for y in [30, 50, 69] {
            for x in 40..<159 {
                let a = p(x, y), b = p(x + 1, y)
                XCTAssertLessThan(abs(a[0] - b[0]) + abs(a[1] - b[1]), 60, "detail tersisa di \(x),\(y)")
                XCTAssertEqual(a[3], 255)
            }
            // Dua rahasia berbeda dengan warna rata-rata sama harus nyaris tak terbedakan.
            for x in 40..<160 { XCTAssertLessThan(abs(p(x, y)[0] - q(x, y)[0]), 60, "rahasia terbedakan di \(x),\(y)") }
        }
        XCTAssertEqual(p(20, 50), [255, 255, 255, 255])
    }

    func testBlurAlsoHidesAnnotationsBelowIt() throws {
        let p = pixels(try EditorRenderer.flatten(base(), document: doc([item(.redact, (10, 80), (14, 84)), item(.blur, (0, 72), (40, 98))])))
        XCTAssertGreaterThan(p(12, 82)[0], 60)
    }

    func testCropOutputContainsOnlyCroppedPixels() throws {
        let out = try EditorRenderer.flatten(base(), document: doc([], crop: CGRect(x: 0, y: 72, width: 60, height: 20)))
        XCTAssertEqual(out.width, 60); XCTAssertEqual(out.height, 20)
        let p = pixels(out)
        for x in 0..<60 { for y in 0..<20 { XCTAssertEqual(p(x, y), [255, 255, 255, 255]) } }
    }

    func testFlattenKeepsUntouchedPixelsUpright() throws {
        let a = pixels(base()), b = pixels(try EditorRenderer.flatten(base(), document: doc([])))
        for (x, y) in [(41, 31), (45, 31), (100, 69), (100, 71), (5, 5)] { XCTAssertEqual(a(x, y), b(x, y)) }
    }

    func testEveryKindDraws() throws {
        for kind in Annotation.Kind.allCases {
            let out = try EditorRenderer.flatten(base(), document: doc([item(kind, (45, 35), (150, 65), color: .blue, text: "Halo\nDunia")]))
            let p = pixels(out), q = pixels(base())
            XCTAssertTrue((0..<200).contains { x in (0..<100).contains { y in p(x, y) != q(x, y) } }, "\(kind)")
        }
    }

    // MARK: Undo/redo

    func testUndoRedo() {
        var h = EditHistory(doc([]))
        let one = doc([item(.line, (0, 0), (9, 9))]), two = doc(one.annotations, crop: CGRect(x: 0, y: 0, width: 5, height: 5))
        h.commit(one); h.commit(one); h.commit(two)
        XCTAssertEqual(h.undo(), one)
        XCTAssertEqual(h.undo(), doc([]), "commit tanpa perubahan tidak boleh jadi langkah")
        XCTAssertNil(h.undo())
        XCTAssertEqual(h.redo(), one)
        XCTAssertTrue(h.canRedo)
        h.commit(doc([]))
        XCTAssertFalse(h.canRedo, "langkah baru menghapus redo")
        XCTAssertNil(h.redo())
        XCTAssertEqual(h.undo(), one)
    }

    // MARK: Objek

    func testHitTestPrefersTopmostAndRespectsOutline() {
        let d = doc([item(.redact, (0, 0), (50, 50)), item(.rect, (0, 0), (100, 100)), item(.line, (0, 80), (100, 80))])
        XCTAssertEqual(d.hit(CGPoint(x: 50, y: 81), tolerance: 3)?.kind, .line)
        XCTAssertEqual(d.hit(CGPoint(x: 25, y: 25), tolerance: 3)?.kind, .redact, "isi kotak kosong tidak menghalangi objek di bawahnya")
        XCTAssertEqual(d.hit(CGPoint(x: 70, y: 60), tolerance: 3)?.kind, .rect)
        XCTAssertNil(d.hit(CGPoint(x: 150, y: 150), tolerance: 3))
    }

    func testMoveAndResize() {
        let r = item(.rect, (10, 20), (30, 50))
        XCTAssertEqual(r.moved(dx: 5, dy: -5).rect, CGRect(x: 15, y: 15, width: 20, height: 30))
        XCTAssertEqual(r.handles.count, 4)
        XCTAssertEqual(r.resized(handle: 1, to: CGPoint(x: 40, y: 0)).rect, CGRect(x: 10, y: 0, width: 30, height: 50))
        let l = item(.arrow, (0, 0), (10, 10))
        XCTAssertEqual(l.handles.count, 2)
        XCTAssertEqual(l.resized(handle: 0, to: CGPoint(x: 3, y: 4)).start, CGPoint(x: 3, y: 4))
        XCTAssertTrue(item(.step, (0, 0), (0, 0)).handles.isEmpty)
    }

    func testStepsRenumberAfterDelete() {
        let a = item(.step, (0, 0), (0, 0)), b = item(.step, (9, 9), (9, 9)), c = item(.step, (20, 20), (20, 20))
        XCTAssertEqual(doc([a, item(.line, (0, 0), (1, 1)), b, c]).stepNumber(c.id), 3)
        XCTAssertEqual(doc([a, c]).stepNumber(c.id), 2)
    }

    func testConstrainedDrag() {
        XCTAssertEqual(Annotation.constrain(CGPoint(x: 30, y: -10), from: .zero, kind: .rect), CGPoint(x: 30, y: -30))
        let p = Annotation.constrain(CGPoint(x: 30, y: 2), from: .zero, kind: .line)
        XCTAssertEqual(p.y, 0, accuracy: 0.001)
    }
}
