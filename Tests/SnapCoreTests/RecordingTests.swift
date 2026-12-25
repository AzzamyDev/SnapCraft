import XCTest
@testable import SnapCore

final class RecordingTests: XCTestCase {
    var tmp: URL!
    let date = Date(timeIntervalSince1970: 1_798_211_052) // 2026-12-25 15.04.12 UTC
    let utc = TimeZone(identifier: "UTC")!
    override func setUpWithError() throws {
        tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: tmp) }
    func video(_ id: UUID = UUID()) -> Shot { Shot(id: id, date: date, label: "Rekaman area", app: "X", width: 100, height: 50, kind: .video, duration: 65) }

    /// Index dari Fase 1 sampai 3 tidak punya kind dan duration.
    func testOldIndexStillReadsAsImages() throws {
        let id = UUID()
        try Data([1]).write(to: tmp.appendingPathComponent("\(id.uuidString).png"))
        let json = #"{"shots":[{"id":"\#(id.uuidString)","date":0,"label":"Area","app":"X","width":1,"height":1}],"saved":[]}"#
        try Data(json.utf8).write(to: tmp.appendingPathComponent("index.json"))
        let shot = try XCTUnwrap(ShotLibrary(folder: tmp).shots.first)
        XCTAssertEqual(shot.kind, .image)
        XCTAssertNil(shot.duration)
    }

    func testVideoRegisteredInPlaceAndRestored() throws {
        let lib = try ShotLibrary(folder: tmp), shot = video()
        XCTAssertThrowsError(try lib.register(shot), "tanpa file tidak boleh masuk panel")
        try Data([7]).write(to: lib.mediaURL(shot.id, .video))
        try lib.register(shot)
        XCTAssertEqual(lib.fileURL(shot).pathExtension, "mp4")
        let again = try ShotLibrary(folder: tmp)
        XCTAssertEqual(again.shots, [shot])
        try again.remove(shot.id)
        XCTAssertFalse(FileManager.default.fileExists(atPath: lib.fileURL(shot).path))
    }

    /// Crash saat merekam: file ada, catatan tidak.
    func testOrphanVideosAreReported() throws {
        let lib = try ShotLibrary(folder: tmp), known = video(), lost = UUID()
        try Data([7]).write(to: lib.mediaURL(known.id, .video)); try lib.register(known)
        try Data([8]).write(to: lib.mediaURL(lost, .video))
        XCTAssertEqual(try ShotLibrary(folder: tmp).orphanVideos().map(\.id), [lost])
    }

    func testVideoSavedAsMP4AndNeverOverwrites() throws {
        let source = tmp.appendingPathComponent("a.mp4"), store = FileStore(defaultFolder: tmp.appendingPathComponent("Movies"))
        try Data([5]).write(to: source)
        let a = try store.save(.file(source), settings: StorageSettings(), date: date, app: "X", zone: utc)
        let b = try store.save(.file(source), settings: StorageSettings(), date: date, app: "X", zone: utc)
        XCTAssertEqual(a.url.lastPathComponent, "2026-12-25 15.04.12.mp4")
        XCTAssertEqual(b.url.lastPathComponent, "2026-12-25 15.04.12 2.mp4")
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path), "salinan cadangan tetap ada")
        var s = StorageSettings(); s.naming = .sequence
        XCTAssertEqual(try store.save(.file(source), settings: s, date: date, app: "X", zone: utc).url.lastPathComponent, "Rekaman 0001.mp4")
    }

    func testEachKindHasItsOwnFolder() throws {
        var s = StorageSettings(); s.folderBookmark = Data([1]); s.videoBookmark = Data([2])
        XCTAssertEqual(s.scoped(to: .image).folderBookmark, Data([1]))
        XCTAssertEqual(s.scoped(to: .video).folderBookmark, Data([2]))
        XCTAssertEqual(try JSONDecoder().decode(StorageSettings.self, from: JSONEncoder().encode(s)), s)
        s.videoBookmark = nil
        XCTAssertNil(s.scoped(to: .video).folderBookmark, "rekaman tidak ikut folder screenshot")
        XCTAssertNil(s.scoped(to: .scroll).folderBookmark, "scroll juga tidak")
        s[.scroll] = Data([3])
        XCTAssertEqual(s.scoped(to: .scroll).folderBookmark, Data([3]))
        XCTAssertEqual(try JSONDecoder().decode(StorageSettings.self, from: JSONEncoder().encode(s)), s)
    }

    func testVideoSizeIsEvenAndCodecFitsLargeScreens() {
        var v = VideoFormat(CGSize(width: 100.5, height: 33.5), scale: 2)
        XCTAssertEqual([v.width, v.height], [200, 66]); XCTAssertEqual(v.points, CGSize(width: 100, height: 33)); XCTAssertFalse(v.needsHEVC)
        v = VideoFormat(CGSize(width: 1470, height: 956), scale: 2)
        XCTAssertEqual([v.width, v.height], [2940, 1912]); XCTAssertFalse(v.needsHEVC)
        XCTAssertTrue(VideoFormat(CGSize(width: 2560, height: 1440), scale: 2).needsHEVC)
        v = VideoFormat(CGSize(width: 1, height: 1), scale: 1)
        XCTAssertEqual([v.width, v.height], [2, 2])
    }

    func testClock() {
        XCTAssertEqual(Clock.text(0), "0:00"); XCTAssertEqual(Clock.text(65.9), "1:05"); XCTAssertEqual(Clock.text(3723), "1:02:03")
    }
}
