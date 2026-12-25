import Foundation
import ImageIO

public enum MediaKind: String, Codable, CaseIterable, Sendable {
    case image, video, scroll
    public var fileExtension: String { self == .video ? "mp4" : "png" }
    /// Awalan untuk nama nomor urut.
    var stem: String {
        switch self {
        case .image: return "Screenshot "
        case .video: return L("Rekaman ")
        case .scroll: return "Scroll "
        }
    }
}

public struct Shot: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let date: Date
    public let label: String
    public let app: String
    public let width: Int
    public let height: Int
    public var savedPath: String?
    public let kind: MediaKind
    /// Detik, hanya untuk video.
    public let duration: Double?

    public init(id: UUID = UUID(), date: Date, label: String, app: String, width: Int, height: Int, savedPath: String? = nil,
                kind: MediaKind = .image, duration: Double? = nil) {
        self.id = id; self.date = date; self.label = label; self.app = app
        self.width = width; self.height = height; self.savedPath = savedPath
        self.kind = kind; self.duration = duration
    }

    /// Index dari versi lama tidak punya `kind`.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        date = try c.decode(Date.self, forKey: .date)
        label = try c.decode(String.self, forKey: .label)
        app = try c.decode(String.self, forKey: .app)
        width = try c.decode(Int.self, forKey: .width)
        height = try c.decode(Int.self, forKey: .height)
        savedPath = try c.decodeIfPresent(String.self, forKey: .savedPath)
        kind = try c.decodeIfPresent(MediaKind.self, forKey: .kind) ?? .image
        duration = try c.decodeIfPresent(Double.self, forKey: .duration)
    }
}

extension Shot {
    /// File di folder user masih ada, bukan hanya pernah disimpan.
    public var hasSavedFile: Bool { savedPath.map { FileManager.default.fileExists(atPath: $0) } ?? false }
}

/// File yang dibuat app, dipakai supaya pembersihan tidak menyentuh file lain.
public struct SavedFile: Codable, Equatable, Sendable {
    public let path: String
    public let date: Date
    public let size: Int
    public let modified: Date
}

/// Isi panel. Setiap hasil disalin ke Application Support lebih dulu, jadi tidak hilang saat crash.
public final class ShotLibrary {
    struct Index: Codable { var shots: [Shot] = []; var saved: [SavedFile] = [] }

    public let folder: URL
    private var index = Index()
    private var indexURL: URL { folder.appendingPathComponent("index.json") }
    public var shots: [Shot] { index.shots }

    public init(folder: URL) throws {
        self.folder = folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: indexURL) {
            if let decoded = try? JSONDecoder().decode(Index.self, from: data) {
                index = decoded
            } else {
                // Jangan buang index yang rusak; simpan untuk diperiksa.
                let backup = folder.appendingPathComponent("index-rusak-\(UUID().uuidString).json")
                try? FileManager.default.moveItem(at: indexURL, to: backup)
            }
        }
        index.shots.removeAll { !FileManager.default.fileExists(atPath: fileURL($0).path) }
        recoverOrphans()
    }

    /// Gambar tanpa catatan (crash saat menulis, index rusak) dikembalikan ke panel sebagai belum disimpan.
    private func recoverOrphans() {
        let known = Set(index.shots.map(\.id))
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let found = files.compactMap { url -> Shot? in
            guard url.pathExtension == "png", let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent), !known.contains(id),
                  let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = info[kCGImagePropertyPixelWidth] as? Int, let height = info[kCGImagePropertyPixelHeight] as? Int else { return nil }
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
            return Shot(id: id, date: date, label: "Dipulihkan", app: "", width: width, height: height)
        }
        guard !found.isEmpty else { return }
        index.shots = (index.shots + found).sorted { $0.date > $1.date }
        try? persist()
    }

    public func mediaURL(_ id: UUID, _ kind: MediaKind) -> URL { folder.appendingPathComponent("\(id.uuidString).\(kind.fileExtension)") }
    public func fileURL(_ shot: Shot) -> URL { mediaURL(shot.id, shot.kind) }
    public func imageURL(_ id: UUID) -> URL { mediaURL(id, .image) }

    /// Rekaman tanpa catatan, misalnya karena crash. Durasi dan ukurannya dibaca di lapisan app.
    public func orphanVideos() -> [(id: UUID, url: URL)] {
        let known = Set(index.shots.map(\.id))
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { url in
            guard url.pathExtension == "mp4", let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent), !known.contains(id) else { return nil }
            return (id, url)
        }
    }

    /// Catat hasil yang filenya sudah ditulis langsung di folder ini.
    public func register(_ shot: Shot) throws {
        guard FileManager.default.fileExists(atPath: fileURL(shot).path) else { throw CocoaError(.fileNoSuchFile) }
        index.shots.insert(shot, at: 0)
        try persist()
    }

    private func persist() throws { try JSONEncoder().encode(index).write(to: indexURL, options: .atomic) }

    public func add(_ shot: Shot, png: Data) throws {
        try png.write(to: imageURL(shot.id), options: .atomic)
        index.shots.insert(shot, at: 0)
        try persist()
    }

    public func markSaved(_ id: UUID, url: URL) throws {
        guard let i = index.shots.firstIndex(where: { $0.id == id }) else { return }
        index.shots[i].savedPath = url.path
        if let info = Self.fileInfo(url.path) {
            index.saved.append(SavedFile(path: url.path, date: index.shots[i].date, size: info.size, modified: info.modified))
        }
        try persist()
    }

    public func remove(_ id: UUID) throws {
        guard let shot = index.shots.first(where: { $0.id == id }) else { return }
        index.shots.removeAll { $0.id == id }
        try persist()
        try? FileManager.default.removeItem(at: fileURL(shot))
    }

    /// Hapus hasil yang belum disimpan lewat Trash. Jika Trash gagal, hasil tetap di panel.
    public func discard(_ id: UUID, trash: (URL) throws -> Void) throws {
        guard let shot = index.shots.first(where: { $0.id == id }) else { return }
        try trash(fileURL(shot))
        index.shots.removeAll { $0.id == id }
        try persist()
    }

    /// Hanya hasil yang filenya benar-benar ada di folder user yang boleh keluar dari panel karena waktu.
    public func expired(after seconds: TimeInterval, now: Date) -> [UUID] {
        index.shots.filter { $0.hasSavedFile && now.timeIntervalSince($0.date) >= seconds }.map(\.id)
    }

    static func fileInfo(_ path: String) -> (size: Int, modified: Date)? {
        guard let a = try? FileManager.default.attributesOfItem(atPath: path),
              let size = (a[.size] as? NSNumber)?.intValue, let date = a[.modificationDate] as? Date else { return nil }
        return (size, date)
    }

    /// Pindahkan file lama buatan app ke Trash. File yang sudah diubah user dilewati.
    @discardableResult
    public func cleanup(days: Int, now: Date, trash: (URL) throws -> Void) -> Int {
        guard days > 0 else { return 0 }
        var moved = 0
        var keep: [SavedFile] = []
        for file in index.saved {
            guard now.timeIntervalSince(file.date) >= Double(days) * 86_400 else { keep.append(file); continue }
            guard let info = Self.fileInfo(file.path) else { continue }
            guard info.size == file.size, abs(info.modified.timeIntervalSince(file.modified)) < 1 else { continue }
            do { try trash(URL(fileURLWithPath: file.path)); moved += 1 } catch { keep.append(file) }
        }
        index.saved = keep
        try? persist()
        return moved
    }
}
