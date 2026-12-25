import CoreGraphics
import XCTest
@testable import SnapCore

final class PreviewLayoutTests: XCTestCase {
    func testTallResultKeepsItsWidth() {
        let visible = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = PreviewLayout.frame(CGSize(width: 1200, height: 9000), scale: 2, visible: visible, below: 700)
        XCTAssertEqual(frame.width, 600)
        XCTAssertLessThanOrEqual(frame.maxY, 700)
        XCTAssertFalse(PreviewLayout.isTall(CGSize(width: 100, height: 300)))
    }

    func testPreviewFitsBelowPanel() {
        let visible = CGRect(x: 0, y: 70, width: 1470, height: 850), limit: CGFloat = 780
        for pixels in [CGSize(width: 2940, height: 1912), CGSize(width: 600, height: 9000), CGSize(width: 9000, height: 40), CGSize(width: 4, height: 4)] {
            let f = PreviewLayout.frame(pixels, scale: 2, visible: visible, below: limit)
            XCTAssertTrue(visible.contains(f), "\(f)"); XCTAssertLessThan(f.maxY, limit)
        }
        XCTAssertEqual(PreviewLayout.frame(CGSize(width: 1000, height: 800), scale: 2, visible: visible, below: limit).size, CGSize(width: 500, height: 400))
    }
}
