import CoreGraphics
import XCTest
@testable import SnapCore

final class TextLayoutTests: XCTestCase {
    func testJoinKeepsOrderAndParagraphs() {
        let lines = [RecognizedLine("Judul", CGRect(x: 0, y: 0, width: 1, height: 0.1)), RecognizedLine(" satu ", CGRect(x: 0, y: 0.3, width: 1, height: 0.1)),
                     RecognizedLine("  ", CGRect(x: 0, y: 0.41, width: 1, height: 0.1)), RecognizedLine("dua", CGRect(x: 0, y: 0.42, width: 1, height: 0.1)),
                     RecognizedLine("kolom dua", CGRect(x: 0.5, y: 0, width: 1, height: 0.1))]
        XCTAssertEqual(TextLayout.join(lines), "Judul\n\nsatu\ndua\nkolom dua")
        XCTAssertEqual(TextLayout.join([]), "")
    }

    func testSummaryIsOneShortLine() {
        XCTAssertEqual(TextLayout.summary("a\n\nb  c"), "a b c")
        XCTAssertEqual(TextLayout.summary(String(repeating: "x", count: 100), limit: 10), "xxxxxxxxx…")
    }

    func testTextHotKeyIsNotABuiltInShortcut() throws {
        XCTAssertEqual(HotKeySettings()[.text].display, "⇧⌘6")
        XCTAssertEqual(HotKeySettings()[.scroll].display, "⇧⌘7")
        var s = HotKeySettings()
        for (i, a) in [HotKeyAction.fullScreen, .area, .toolbar].enumerated() { try s.assign(KeyCombo(keyCode: UInt32(100 + i), modifiers: .command, key: "\(i)"), to: a) }
        XCTAssertFalse(s.overlapsBuiltIn)
    }

    private func piece(_ t: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat) -> RecognizedLine { RecognizedLine(t, CGRect(x: x, y: y, width: w, height: 20)) }

    func testRowsAreJoinedLeftToRight() {
        // Daftar pengaturan: label kiri, isi pendek kanan.
        let rows = (0..<4).flatMap { [piece("⌘\($0)", 500, CGFloat($0) * 40 + 3, 30), piece("Label \($0)", 0, CGFloat($0) * 40, 200)] }
        XCTAssertEqual(TextLayout.readingOrder(rows).map(\.text), (0..<4).map { "Label \($0) ⌘\($0)" })
        XCTAssertTrue(TextLayout.readingOrder([]).isEmpty)
    }

    func testColumnsAreReadOneAtATime() {
        let columns = (0..<4).flatMap { [piece("kanan\($0)", 400, CGFloat($0) * 25, 300), piece("kiri\($0)", 0, CGFloat($0) * 25, 300)] }
        XCTAssertEqual(TextLayout.readingOrder(columns).map(\.text), (0..<4).map { "kiri\($0)" } + (0..<4).map { "kanan\($0)" })
    }

    func testDetectionFindsLinesAndIgnoresNoise() {
        let w = 100, h = 60; var map = [Float](repeating: 0, count: w * h)
        for y in 10..<20 { for x in 10..<60 { map[y * w + x] = 0.9 } }
        for y in 40..<50 { for x in 20..<90 { map[y * w + x] = 0.4 } } // terlalu lemah
        map[5 * w + 95] = 1 // bintik
        let boxes = map.withUnsafeBufferPointer { TextDetection.boxes($0, width: w, height: h) }
        XCTAssertEqual(boxes.count, 1)
        XCTAssertTrue(boxes[0].contains(CGRect(x: 10, y: 10, width: 50, height: 10))); XCTAssertLessThan(boxes[0].height, 32)
    }

    func testCTCDropsRepeatsAndBlanks() {
        let keys = ["a", "b"], path = [0, 1, 1, 0, 1, 3, 2] // kosong a a kosong a spasi b
        var scores = [Float](repeating: 0, count: path.count * 4)
        for (i, c) in path.enumerated() { scores[i * 4 + c] = 0.8 }
        let r = scores.withUnsafeBufferPointer { CTC.decode($0, steps: path.count, classes: 4, keys: keys) }
        XCTAssertEqual(r.text, "aa b"); XCTAssertEqual(r.confidence, 0.8, accuracy: 0.001)
    }
}
