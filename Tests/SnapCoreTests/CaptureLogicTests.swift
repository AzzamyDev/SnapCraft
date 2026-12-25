import XCTest
@testable import SnapCore

final class CaptureLogicTests: XCTestCase {
    let combo = KeyCombo(keyCode: 0, modifiers: [.command, .option], key: "A")

    func testDefaultHotKeys() {
        let s = HotKeySettings()
        XCTAssertEqual(s[.fullScreen].display, "⇧⌘3")
        XCTAssertEqual(s[.area].display, "⇧⌘4")
        XCTAssertEqual(s[.toolbar].display, "⇧⌘5")
    }

    func testComboDisplayUsesAppleModifierOrder() {
        XCTAssertEqual(KeyCombo(keyCode: 0, modifiers: [.command, .shift, .option, .control], key: "A").display, "⌃⌥⇧⌘A")
    }

    func testComboNeedsRealModifierUnlessFunctionKey() {
        XCTAssertFalse(KeyCombo(keyCode: 0, modifiers: [], key: "A").isValid)
        XCTAssertFalse(KeyCombo(keyCode: 0, modifiers: [.shift], key: "A").isValid)
        XCTAssertTrue(combo.isValid)
        XCTAssertTrue(KeyCombo(keyCode: 96, modifiers: [], key: "F5").isValid)
        XCTAssertFalse(KeyCombo(keyCode: 3, modifiers: [], key: "F").isValid)
    }

    func testAssignRejectsDuplicateAndInvalid() throws {
        var s = HotKeySettings()
        XCTAssertThrowsError(try s.assign(s[.area], to: .fullScreen)) { XCTAssertEqual($0 as? HotKeyError, .usedBy(.area)) }
        XCTAssertThrowsError(try s.assign(KeyCombo(keyCode: 0, modifiers: [], key: "A"), to: .area)) { XCTAssertEqual($0 as? HotKeyError, .needsModifier) }
        XCTAssertEqual(s, HotKeySettings())
        try s.assign(s[.area], to: .area)
        try s.assign(combo, to: .area)
        XCTAssertEqual(s[.area], combo)
    }

    /// Fase berikutnya menambah aksi; pengaturan lama harus tetap terbaca.
    func testHotKeysRoundTripAndIgnoreUnknownActions() throws {
        var s = HotKeySettings()
        try s.assign(combo, to: .toolbar)
        XCTAssertEqual(try JSONDecoder().decode(HotKeySettings.self, from: JSONEncoder().encode(s)), s)
        let json = Data(#"{"custom":{"masaDepan":{"keyCode":1,"modifiers":256,"key":"S"}}}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(HotKeySettings.self, from: json), HotKeySettings())
    }

    func testBuiltInConflictOnlyForSameCombo() throws {
        var s = HotKeySettings()
        XCTAssertTrue(s.overlapsBuiltIn)
        for (i, a) in HotKeyAction.allCases.enumerated() {
            try s.assign(KeyCombo(keyCode: UInt32(i), modifiers: [.control, .option], key: "\(i)"), to: a)
        }
        XCTAssertFalse(s.overlapsBuiltIn)
    }

    func testTopmostWindowIsFirstMatchInFrontToBackOrder() {
        func w(_ id: UInt32, _ r: CGRect, layer: Int = 0, alpha: Double = 1, pid: Int32 = 1) -> WindowInfo {
            WindowInfo(id: id, frame: r, app: "App", pid: pid, layer: layer, alpha: alpha)
        }
        let big = CGRect(x: -500, y: 0, width: 400, height: 400)
        let list = [w(1, big, pid: 99), w(2, big, layer: 25), w(3, big, alpha: 0), w(4, CGRect(x: -500, y: 0, width: 10, height: 10)),
                    w(5, CGRect(x: -500, y: 0, width: 100, height: 100)), w(6, big)]
        let usable = WindowPicker.selectable(list, excludingPID: 99)
        XCTAssertEqual(usable.map(\.id), [5, 6])
        XCTAssertEqual(WindowPicker.topmost(at: CGPoint(x: -495, y: 5), in: usable)?.id, 5)
        XCTAssertEqual(WindowPicker.topmost(at: CGPoint(x: -200, y: 300), in: usable)?.id, 6)
        XCTAssertNil(WindowPicker.topmost(at: CGPoint(x: 10, y: 10), in: usable))
    }
}
