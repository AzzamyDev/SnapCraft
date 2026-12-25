import XCTest
@testable import SnapCore

final class SnapCoreTests: XCTestCase {
    var tmp: URL!
    let utc = TimeZone(identifier: "UTC")!
    let date = Date(timeIntervalSince1970: 1_798_211_052) // 2026-12-25 15.04.12 UTC
    let bytes = Data([1, 2, 3])

    override func setUpWithError() throws {
        tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: tmp) }

    func shot(_ d: Date? = nil) -> Shot { Shot(date: d ?? date, label: "Area", app: "Catatan", width: 10, height: 10) }

    func testSelectionInAnyDirectionAndClamped() {
        let bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
        XCTAssertEqual(Geometry.selection(from: CGPoint(x: 80, y: 70), to: CGPoint(x: 20, y: 10), in: bounds), CGRect(x: 20, y: 10, width: 60, height: 60))
        XCTAssertEqual(Geometry.selection(from: CGPoint(x: 50, y: 50), to: CGPoint(x: 200, y: -20), in: bounds), CGRect(x: 50, y: 0, width: 50, height: 50))
    }

    func testMultiMonitorLocalCoordinates() {
        let left = CGRect(x: -1920, y: -200, width: 1920, height: 1080)
        XCTAssertEqual(Geometry.local(CGRect(x: -1900, y: -100, width: 300, height: 200), display: left), CGRect(x: 20, y: 100, width: 300, height: 200))
    }

    func testPixelAlignment() {
        let r = Geometry.pixelAligned(CGRect(x: 10.3, y: 10.3, width: 20, height: 20), scale: 2)
        XCTAssertEqual(r.minX, 10.5)
        XCTAssertEqual(Geometry.pixelSize(r.size, scale: 2).width, 40)
    }

    func testNames() {
        XCTAssertEqual(FileNaming.baseName(.dateTime, date: date, app: "X", existing: [], zone: utc), "2026-12-25 15.04.12")
        XCTAssertEqual(FileNaming.baseName(.appDate, date: date, app: "A/B", existing: [], zone: utc), "A-B 2026-12-25")
        XCTAssertEqual(FileNaming.baseName(.sequence, date: date, app: "X", existing: ["Screenshot 0009.png", "lain.png"], zone: utc), "Screenshot 0010")
        XCTAssertEqual(FileNaming.subfolder(.month, date: date, app: "X", zone: utc), "2026-12")
        XCTAssertEqual(FileNaming.sanitize("../"), "-")
        XCTAssertEqual(FileNaming.sanitize(""), "Lainnya")
    }

    func testNameCollisionNeverOverwrites() throws {
        let store = FileStore(defaultFolder: tmp.appendingPathComponent("Default"))
        let a = try store.save(bytes, settings: StorageSettings(), date: date, app: "X", zone: utc)
        let b = try store.save(Data([9]), settings: StorageSettings(), date: date, app: "X", zone: utc)
        XCTAssertEqual(b.url.lastPathComponent, "2026-12-25 15.04.12 2.png")
        XCTAssertEqual(try Data(contentsOf: a.url), bytes)
    }

    func testDefaultSavesDirectlyInFolderWithoutSubfolder() throws {
        let folder = tmp.appendingPathComponent("Default")
        let result = try FileStore(defaultFolder: folder).save(bytes, settings: StorageSettings(), date: date, app: "X", zone: utc)
        XCTAssertEqual(result.url.path, folder.appendingPathComponent("2026-12-25 15.04.12.png").path)
    }

    func testMissingFolderFallsBack() throws {
        let chosen = tmp.appendingPathComponent("Pilihan")
        try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: true)
        var settings = StorageSettings()
        settings.folderBookmark = try chosen.bookmarkData()
        let store = FileStore(defaultFolder: tmp.appendingPathComponent("Default"))
        XCTAssertFalse(try store.save(bytes, settings: settings, date: date, app: "X").usedFallback)
        try FileManager.default.removeItem(at: chosen)
        let result = try store.save(bytes, settings: settings, date: date, app: "X")
        XCTAssertTrue(result.usedFallback)
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.url.path))
    }

    func testPanelRestoredAfterRelaunch() throws {
        let item = shot()
        try ShotLibrary(folder: tmp).add(item, png: bytes)
        let reopened = try ShotLibrary(folder: tmp)
        XCTAssertEqual(reopened.shots.map(\.id), [item.id])
        XCTAssertEqual(try Data(contentsOf: reopened.imageURL(item.id)), bytes)
    }

    func testUnsavedShotNeverExpires() throws {
        let lib = try ShotLibrary(folder: tmp)
        let unsaved = shot(), saved = shot()
        try lib.add(unsaved, png: bytes)
        try lib.add(saved, png: bytes)
        try lib.markSaved(saved.id, url: lib.imageURL(saved.id))
        XCTAssertEqual(lib.expired(after: 10, now: date.addingTimeInterval(11)), [saved.id])
    }

    func testCleanupSkipsEditedAndRecentFiles() throws {
        let lib = try ShotLibrary(folder: tmp.appendingPathComponent("Lib"))
        var urls: [URL] = []
        for (i, d) in [date, date, date.addingTimeInterval(40 * 86_400)].enumerated() {
            let item = shot(d), url = tmp.appendingPathComponent("\(i).png")
            try bytes.write(to: url)
            try lib.add(item, png: bytes)
            try lib.markSaved(item.id, url: url)
            urls.append(url)
        }
        try Data([1, 2, 3, 4]).write(to: urls[1])
        var trashed: [String] = []
        lib.cleanup(days: 30, now: date.addingTimeInterval(41 * 86_400)) { trashed.append($0.lastPathComponent) }
        XCTAssertEqual(trashed, ["0.png"])
    }

    func testBuiltInShortcutDetection() {
        XCTAssertTrue(SystemShortcuts.builtInStillEnabled(nil))
        let off: [String: Any] = ["enabled": NSNumber(value: false)]
        XCTAssertFalse(SystemShortcuts.builtInStillEnabled(["28": off, "30": off, "184": off]))
        XCTAssertTrue(SystemShortcuts.builtInStillEnabled(["28": off, "30": off]))
    }
}
