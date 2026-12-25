import CoreText
import XCTest
@testable import SnapCore

final class StitcherTests: XCTestCase {
    private let width = 240, view = 200

    /// Halaman panjang berisi teks sungguhan, BGRA, baris pertama di atas.
    private func page(_ height: Int) -> [UInt32] {
        var pixels = [UInt32](repeating: 0, count: width * height)
        pixels.withUnsafeMutableBytes { raw in
            let c = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue)!
            c.setFillColor(CGColor(gray: 1, alpha: 1))
            c.fill(CGRect(x: 0, y: 0, width: width, height: height))
            let font = CTFontCreateWithName("Helvetica" as CFString, 13, nil)
            for (i, y) in stride(from: 16, to: height, by: 18).enumerated() where i % 7 != 6 {
                let text = "\(i * 7919 % 9973) baris \(i) isi \(i * i * 31 % 8887) kata"
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
                c.textPosition = CGPoint(x: 8 + i * 5 % 30, y: height - y)
                CTLineDraw(line, c)
            }
        }
        return pixels
    }

    private func frame(_ page: [UInt32], at y: Int) -> [UInt32] {
        (0..<view).flatMap { row -> [UInt32] in
            let source = y + row
            guard source >= 0, source < page.count / width else { return [UInt32](repeating: 0xFFFF_FFFF, count: width) }
            return Array(page[(source * width)..<((source + 1) * width)])
        }
    }

    private func band(_ frame: [UInt32], rows: Range<Int>, seed: Int) -> [UInt32] {
        var f = frame
        for y in rows { for x in 0..<width { f[y * width + x] = (x / 9 + y / 5 + seed) % 3 == 0 ? 0xFF20_4060 : 0xFFE0_D0C0 } }
        return f
    }

    private func make(limit: Int = 400_000_000) -> Stitcher { Stitcher(width: width, height: view, limit: limit)! }

    @discardableResult
    private func add(_ s: Stitcher, _ f: [UInt32]) -> Stitcher.Step { f.withUnsafeBytes { s.add($0.baseAddress!, bytesPerRow: width * 4) } }

    private func result(_ s: Stitcher) throws -> [UInt32] {
        let image = try XCTUnwrap(s.makeImage(colorSpace: CGColorSpaceCreateDeviceRGB()))
        XCTAssertEqual(image.width, width)
        let data = try XCTUnwrap(image.dataProvider?.data) as Data
        return data.withUnsafeBytes { Array($0.bindMemory(to: UInt32.self)) }
    }

    private func rgb(_ p: ArraySlice<UInt32>) -> [UInt32] { p.map { $0 & 0xFFFFFF } }
    private func assertSame(_ a: [UInt32], _ b: [UInt32], _ note: String = "", line: UInt = #line) {
        XCTAssertEqual(a.count / width, b.count / width, note, line: line)
        guard a.count == b.count else { return }
        let wrong = (0..<a.count / width).filter { rgb(a[($0 * width)..<(($0 + 1) * width)]) != rgb(b[($0 * width)..<(($0 + 1) * width)]) }
        XCTAssertTrue(wrong.isEmpty, "\(note) baris beda: \(wrong.prefix(10))", line: line)
    }

    func testScrollAtVariousSpeedsRebuildsThePage() throws {
        let p = page(900), s = make()
        XCTAssertEqual(add(s, frame(p, at: 0)), .started)
        var y = 0
        for step in [1, 3, 18, 40, 90, 150, 60, 126, 7, 100, 105] {
            y += step
            let before = s.rows
            add(s, frame(p, at: y))
            XCTAssertTrue(s.rows == y + view || s.rows == before, "langkah \(step)")
        }
        XCTAssertEqual(y, 700)
        assertSame(try result(s), p)
    }

    func testSlowScrollAccumulates() throws {
        let p = page(400), s = make()
        for y in 0...120 { XCTAssertNotEqual(add(s, frame(p, at: y)), .lost) }
        XCTAssertGreaterThanOrEqual(s.rows, view + 117)
        assertSame(try result(s), Array(p.prefix(s.rows * width)))
    }

    func testStickyHeaderAndFooterAppearOnce() throws {
        let p = page(800), s = make()
        func f(_ y: Int) -> [UInt32] { band(band(frame(p, at: y), rows: 0..<30, seed: 1), rows: 176..<200, seed: 2) }
        for y in [0, 35, 90, 160, 200, 275, 330] { XCTAssertNotEqual(add(s, f(y)), .lost) }
        let expected = band(Array(p.prefix((330 + view) * width)), rows: 0..<30, seed: 1)
        let image = try result(s)
        XCTAssertEqual(image.count / width, 530)
        assertSame(Array(image.prefix(506 * width)), Array(expected.prefix(506 * width)), "isi")
        XCTAssertEqual(rgb(image.suffix(24 * width)), rgb(f(330).suffix(24 * width)))
    }

    func testStaticSidebarDoesNotBreakMatching() {
        let p = page(700), s = make()
        func f(_ y: Int) -> [UInt32] {
            var f = frame(p, at: y)
            for r in 0..<view { for x in 0..<60 { f[r * width + x] = (r / 6 + x / 8) % 2 == 0 ? 0xFF10_1010 : 0xFFD0_D0D0 } }
            return f
        }
        for y in [0, 40, 100, 180] { XCTAssertNotEqual(add(s, f(y)), .lost) }
        XCTAssertEqual(s.rows, 380)
    }

    func testDuplicatesAndSmallAnimationAddNothing() {
        let p = page(600), s = make()
        add(s, frame(p, at: 50))
        XCTAssertEqual(add(s, frame(p, at: 50)), .unchanged)
        var caret = frame(p, at: 50)
        for y in 80..<92 { for x in 100..<104 { caret[y * width + x] = 0xFF00_0000 } }
        XCTAssertEqual(add(s, caret), .unchanged)
        XCTAssertEqual(s.rows, view)
        XCTAssertFalse(s.isLost)
    }

    func testTooFastIsReportedAndRecoversWithoutDamage() throws {
        let p = page(1200), s = make()
        add(s, frame(p, at: 0))
        XCTAssertEqual(add(s, frame(p, at: 70)), .added(70))
        XCTAssertEqual(add(s, frame(p, at: 600)), .lost)
        XCTAssertTrue(s.isLost)
        XCTAssertEqual(s.rows, 270, "bagian yang berhasil tetap ada")
        XCTAssertEqual(add(s, frame(p, at: 150)), .added(80))
        XCTAssertFalse(s.isLost)
        assertSame(try result(s), Array(p.prefix(350 * width)))
    }

    func testScrollingBackDoesNotDuplicate() throws {
        let p = page(900), s = make()
        for y in [0, 80, 160, 90, 20] { add(s, frame(p, at: y)) }
        XCTAssertEqual(s.rows, 360)
        XCTAssertEqual(add(s, frame(p, at: 170)), .added(10), "lompat balik ke bawah dicocokkan dengan frame terbawah")
        add(s, frame(p, at: 250))
        assertSame(try result(s), Array(p.prefix(450 * width)))
    }

    func testBounceAtTheEndIsTrimmed() throws {
        let p = page(500), s = make()
        for y in [0, 100, 200, 300, 330, 312, 300] { add(s, frame(p, at: y)) }
        assertSame(try result(s), p)
    }

    func testStopsAtTheSizeLimitWithIntactResult() throws {
        let p = page(900), s = make(limit: width * 4 * 350)
        for y in [0, 80] { add(s, frame(p, at: y)) }
        XCTAssertEqual(add(s, frame(p, at: 160)), .full)
        assertSame(try result(s), Array(p.prefix(280 * width)))
    }
}
