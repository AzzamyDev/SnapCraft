import Foundation

public struct SaveResult: Sendable {
    public let url: URL
    public let usedFallback: Bool
    public init(url: URL, usedFallback: Bool) { self.url = url; self.usedFallback = usedFallback }
}

public enum StoreError: LocalizedError {
    case folderMissing
    case tooManyNames
    public var errorDescription: String? {
        switch self {
        case .folderMissing: return L("Folder simpan tidak ditemukan.")
        case .tooManyNames: return L("Terlalu banyak file dengan nama yang sama.")
        }
    }
}

/// Isi yang disimpan: PNG dari memori, atau MP4 yang disalin dari file.
public enum FileContent: Sendable {
    case data(Data)
    case file(URL)

    var kind: MediaKind { if case .data = self { return .image } else { return .video } }

    /// Gagal jika tujuan sudah ada.
    func write(to url: URL) throws {
        switch self {
        case .data(let data): try data.write(to: url, options: .withoutOverwriting)
        case .file(let source): try FileManager.default.copyItem(at: source, to: url)
        }
    }
}

public struct FileStore: Sendable {
    public let defaultFolder: URL
    var fm: FileManager { .default }

    public init(defaultFolder: URL) { self.defaultFolder = defaultFolder }

    /// Folder pilihan user, atau nil jika hilang, dilepas, atau ada di Trash.
    public static func resolve(_ bookmark: Data) -> URL? {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting],
                                 relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        return isUsable(url) ? url : nil
    }

    static func isUsable(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
        return exists && isDir.boolValue && !url.pathComponents.contains(".Trash")
    }

    /// Simpan ke folder pilihan; jika gagal, ke folder default. Tidak pernah menimpa file.
    public func save(_ data: Data, settings: StorageSettings, date: Date, app: String, zone: TimeZone = .current) throws -> SaveResult {
        try save(.data(data), settings: settings, date: date, app: app, zone: zone)
    }

    public func save(_ content: FileContent, kind: MediaKind? = nil, settings: StorageSettings, date: Date, app: String, zone: TimeZone = .current) throws -> SaveResult {
        if let bookmark = settings.folderBookmark {
            if let chosen = Self.resolve(bookmark),
               let url = try? write(content, kind: kind, root: chosen, settings: settings, date: date, app: app, zone: zone) {
                return SaveResult(url: url, usedFallback: false)
            }
            try fm.createDirectory(at: defaultFolder, withIntermediateDirectories: true)
            return SaveResult(url: try write(content, kind: kind, root: defaultFolder, settings: settings, date: date, app: app, zone: zone), usedFallback: true)
        }
        try fm.createDirectory(at: defaultFolder, withIntermediateDirectories: true)
        return SaveResult(url: try write(content, kind: kind, root: defaultFolder, settings: settings, date: date, app: app, zone: zone), usedFallback: false)
    }

    public func write(_ content: FileContent, kind: MediaKind? = nil, root: URL, settings: StorageSettings, date: Date, app: String, zone: TimeZone = .current) throws -> URL {
        guard Self.isUsable(root) else { throw StoreError.folderMissing }
        let kind = kind ?? content.kind
        var folder = root
        if let sub = FileNaming.subfolder(settings.subfolder, date: date, app: app, zone: zone) {
            folder = root.appendingPathComponent(sub, isDirectory: true)
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let existing = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
        let base = FileNaming.baseName(settings.naming, date: date, app: app, existing: existing, kind: kind, zone: zone)
        for attempt in 1...9999 {
            let url = folder.appendingPathComponent(FileNaming.candidate(base, attempt: attempt, ext: kind.fileExtension))
            if fm.fileExists(atPath: url.path) { continue }
            do {
                try content.write(to: url)
                return url
            } catch CocoaError.fileWriteFileExists {
                continue
            } catch {
                // File baru yang baru tertulis sebagian (misalnya disk penuh) dibersihkan.
                try? fm.removeItem(at: url)
                throw error
            }
        }
        throw StoreError.tooManyNames
    }
}
