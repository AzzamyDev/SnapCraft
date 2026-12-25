import XCTest
@testable import SnapCore

final class LocalizationTests: XCTestCase {
    func testLanguageFollowsSystemUnlessChosen() {
        XCTAssertEqual(AppLanguage.system.resolved(preferred: ["id-ID", "en-US"]), .indonesian)
        XCTAssertEqual(AppLanguage.system.resolved(preferred: ["en-ID", "id-ID"]), .english)
        XCTAssertEqual(AppLanguage.system.resolved(preferred: ["fr-FR"]), .english)
        XCTAssertEqual(AppLanguage.indonesian.resolved(preferred: ["en-US"]), .indonesian)
    }

    func testInterpolationAndPlural() {
        func text(_ t: LocalizedText, _ l: AppLanguage = .english) -> String { t.text(in: l) }
        XCTAssertEqual(text("\(1) hasil"), "1 capture")
        XCTAssertEqual(text("\(3) hasil"), "3 captures")
        XCTAssertEqual(text("\(1) hasil", .indonesian), "1 hasil")
        XCTAssertEqual(text("Berhenti lebih awal: \("100%@ x")"), "Stopped early: 100%@ x")
        XCTAssertEqual(text("tidak ada di tabel \(2)"), "tidak ada di tabel 2")
    }

    func testStoredLabelsAreTranslatedOnDisplay() {
        Localization.shared.use(.english, preferred: [])
        defer { Localization.shared.use(.indonesian, preferred: []) }
        XCTAssertEqual(L(stored: "Layar penuh (edit)"), "Full screen (edit)")
        XCTAssertEqual(L(stored: "Safari"), "Safari")
        XCTAssertEqual(ShotAge.text(from: Date(timeIntervalSince1970: 0), now: Date(timeIntervalSince1970: 86_400)), "1 day ago")
    }

    /// Setiap `L("…")` di kode harus punya terjemahan dengan jumlah sisipan yang sama.
    func testEveryTextInTheCodeIsTranslated() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "Sources")
        let files = try XCTUnwrap(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)).compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        var found = 0
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for part in source.components(separatedBy: "L(\"").dropFirst() {
                let key = Self.key(part)
                found += 1
                XCTAssertNotNil(English.table[key], "\(file.lastPathComponent): belum diterjemahkan: \(key)")
            }
        }
        XCTAssertGreaterThan(found, 200)
        for (key, value) in English.table {
            XCTAssertEqual(key.components(separatedBy: "%@").count, value.components(separatedBy: "%@").count, key)
        }
    }

    /// Isi literal sampai tanda kutip penutup; sisipan menjadi `%@`.
    private static func key(_ source: String) -> String {
        var out = "", rest = Substring(source)
        while let c = rest.popFirst(), c != "\"" {
            guard c == "\\", let next = rest.popFirst() else { out.append(c); continue }
            guard next == "(" else { out.append(next == "n" ? "\n" : next); continue }
            out += "%@"
            var depth = 1
            while depth > 0, let d = rest.popFirst() { depth += d == "(" ? 1 : d == ")" ? -1 : 0 }
        }
        return out
    }
}
