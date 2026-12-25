import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import SnapCore

final class PanelStorageTests: XCTestCase {
    var tmp: URL!
    let date = Date(timeIntervalSince1970: 1_798_211_052) // 2026-12-25 15.04.12 UTC
    let utc = TimeZone(identifier: "UTC")!

    override func setUpWithError() throws {
        tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: tmp) }

    func png(_ w: Int, _ h: Int) -> Data {
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let d = NSMutableData(), dest = CGImageDestinationCreateWithData(d, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, c.makeImage()!, nil); CGImageDestinationFinalize(dest)
        return d as Data
    }

    func testNotchLayoutHugsNotchAndKeepsRoomBesideIt() {
        let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)
        let l = NotchLayout(screen: screen, menuBarHeight: 33, safeTop: 32, left: CGRect(x: 0, y: 924, width: 645.5, height: 32), right: CGRect(x: 824.5, y: 924, width: 645.5, height: 32))
        XCTAssertTrue(l.hasNotch)
        XCTAssertEqual(l.notchWidth, 179)
        XCTAssertEqual(l.frame(open: true), CGRect(x: 490, y: 784, width: 490, height: 172))
        XCTAssertEqual(l.frame(open: false), CGRect(x: 585, y: 920, width: 300, height: 36))
        XCTAssertEqual(l.recordingFrame, CGRect(x: 554, y: 920, width: 363, height: 36))
    }

    func testWideNotchGrowsPanel() {
        let l = NotchLayout(screen: CGRect(x: 0, y: 0, width: 1700, height: 1100), menuBarHeight: 38, safeTop: 38, left: CGRect(x: 0, y: 1062, width: 720, height: 38), right: CGRect(x: 980, y: 1062, width: 720, height: 38))
        XCTAssertEqual(l.frame(open: false).width, 380)
        XCTAssertEqual(l.frame(open: true).width, 500)
        XCTAssertEqual(l.frame(open: true).height, 178)
    }

    func testCapsuleBelowMenuBarOnOffsetScreenWithoutNotch() {
        let l = NotchLayout(screen: CGRect(x: -1920, y: 100, width: 1920, height: 1080), menuBarHeight: 24, safeTop: 0, left: nil, right: nil)
        XCTAssertFalse(l.hasNotch)
        XCTAssertEqual(l.frame(open: false), CGRect(x: -1110, y: 1114, width: 300, height: 36))
        XCTAssertEqual(l.frame(open: true).maxY, 1150)
        XCTAssertEqual(l.recordingFrame, CGRect(x: -1105, y: 1106, width: 290, height: 44))
        XCTAssertEqual(l.frame(open: true).midX, -960)
    }

    /// Versi berikutnya menambah field; pilihan folder user tidak boleh ikut ter-reset.
    func testStorageSettingsDecodeIsTolerant() throws {
        let s = try JSONDecoder().decode(StorageSettings.self, from: Data(#"{"autoSave":false,"naming":"tidakDikenal"}"#.utf8))
        XCTAssertFalse(s.autoSave)
        XCTAssertEqual(s.naming, .dateTime)
        XCTAssertEqual(s.subfolder, .none)
        var full = StorageSettings(); full.folderBookmark = Data([1]); full.subfolder = .app; full.cleanupDays = 30
        XCTAssertEqual(try JSONDecoder().decode(StorageSettings.self, from: JSONEncoder().encode(full)), full)
    }

    func testExamplePath() {
        var s = StorageSettings()
        let root = URL(fileURLWithPath: "/x/SnapCraft")
        XCTAssertEqual(FileNaming.example(s, root: root, date: date, app: "Catatan", zone: utc), "/x/SnapCraft/2026-12-25 15.04.12.png")
        s.subfolder = .app; s.naming = .sequence
        XCTAssertEqual(FileNaming.example(s, root: root, date: date, app: "Catatan", zone: utc), "/x/SnapCraft/Catatan/Screenshot 0001.png")
    }

    func testRenamedFolderStillFound() throws {
        let a = tmp.appendingPathComponent("Lama"), b = tmp.appendingPathComponent("Baru")
        try FileManager.default.createDirectory(at: a, withIntermediateDirectories: true)
        var s = StorageSettings(); s.folderBookmark = try a.bookmarkData()
        try FileManager.default.moveItem(at: a, to: b)
        let r = try FileStore(defaultFolder: tmp.appendingPathComponent("Default")).save(Data([1]), settings: s, date: date, app: "X", zone: utc)
        XCTAssertFalse(r.usedFallback)
        XCTAssertEqual(r.url.deletingLastPathComponent().lastPathComponent, "Baru")
    }

    func testBothFoldersFailingThrowsSoShotStaysInPanel() throws {
        let blocked = tmp.appendingPathComponent("file")
        try Data([1]).write(to: blocked)
        let store = FileStore(defaultFolder: blocked.appendingPathComponent("Default"))
        XCTAssertThrowsError(try store.save(Data([1]), settings: StorageSettings(), date: date, app: "X"))
    }

    /// Crash di antara penulisan gambar dan index, atau index rusak.
    func testOrphanedImagesAreRecovered() throws {
        let id = UUID()
        try png(12, 8).write(to: tmp.appendingPathComponent("\(id.uuidString).png"))
        try Data("rusak".utf8).write(to: tmp.appendingPathComponent("index.json"))
        try Data([0]).write(to: tmp.appendingPathComponent("bukan-uuid.png"))
        let lib = try ShotLibrary(folder: tmp)
        XCTAssertEqual(lib.shots.map(\.id), [id])
        XCTAssertEqual(lib.shots.first?.width, 12)
        XCTAssertEqual(lib.shots.first?.height, 8)
        XCTAssertNil(lib.shots.first?.savedPath)
        XCTAssertEqual(try ShotLibrary(folder: tmp).shots.map(\.id), [id])
    }

    func testShotWhoseSavedFileVanishedDoesNotExpire() throws {
        let lib = try ShotLibrary(folder: tmp.appendingPathComponent("Lib"))
        let shot = Shot(date: date, label: "Area", app: "X", width: 1, height: 1), url = tmp.appendingPathComponent("a.png")
        try Data([1]).write(to: url)
        try lib.add(shot, png: Data([1])); try lib.markSaved(shot.id, url: url)
        XCTAssertEqual(lib.expired(after: 10, now: date.addingTimeInterval(20)), [shot.id])
        try FileManager.default.removeItem(at: url)
        XCTAssertEqual(lib.expired(after: 10, now: date.addingTimeInterval(20)), [])
    }

    func testDiscardUsesTrashAndKeepsShotWhenTrashFails() throws {
        struct Failed: Error {}
        let lib = try ShotLibrary(folder: tmp)
        let shot = Shot(date: date, label: "Area", app: "X", width: 1, height: 1)
        try lib.add(shot, png: Data([1]))
        XCTAssertThrowsError(try lib.discard(shot.id) { _ in throw Failed() })
        XCTAssertEqual(lib.shots.count, 1)
        try lib.discard(shot.id) { try FileManager.default.moveItem(at: $0, to: self.tmp.appendingPathComponent("trash.bin")) }
        XCTAssertTrue(lib.shots.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: tmp.appendingPathComponent("trash.bin").path))
    }

    func testRelativeAge() {
        XCTAssertEqual(ShotAge.text(from: date, now: date.addingTimeInterval(59)), "baru saja")
        XCTAssertEqual(ShotAge.text(from: date, now: date.addingTimeInterval(125)), "2 menit lalu")
        XCTAssertEqual(ShotAge.text(from: date, now: date.addingTimeInterval(7300)), "2 jam lalu")
        XCTAssertEqual(ShotAge.text(from: date, now: date.addingTimeInterval(200_000)), "2 hari lalu")
    }
}
