import Foundation

public enum SubfolderStyle: String, Codable, CaseIterable, Sendable { case month, day, app, none }
public enum NameStyle: String, Codable, CaseIterable, Sendable { case dateTime, appDate, sequence }

public struct StorageSettings: Codable, Equatable, Sendable {
    /// nil berarti memakai folder default.
    public var folderBookmark: Data?
    public var videoBookmark: Data?
    public var scrollBookmark: Data?
    public var autoSave = true
    public var subfolder = SubfolderStyle.none
    public var naming = NameStyle.dateTime
    /// 0 berarti tidak pernah.
    public var cleanupDays = 0
    public init() {}

    /// Pengaturan dengan `folderBookmark` milik jenis ini.
    public func scoped(to kind: MediaKind) -> StorageSettings {
        var copy = self
        copy.folderBookmark = self[kind]
        return copy
    }

    public subscript(kind: MediaKind) -> Data? {
        get {
            switch kind {
            case .image: return folderBookmark
            case .video: return videoBookmark
            case .scroll: return scrollBookmark
            }
        }
        set {
            switch kind {
            case .image: folderBookmark = newValue
            case .video: videoBookmark = newValue
            case .scroll: scrollBookmark = newValue
            }
        }
    }

    /// Field yang hilang atau tidak dikenal memakai default, tanpa membuang yang lain.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        folderBookmark = try? c.decode(Data.self, forKey: .folderBookmark)
        videoBookmark = try? c.decode(Data.self, forKey: .videoBookmark)
        scrollBookmark = try? c.decode(Data.self, forKey: .scrollBookmark)
        autoSave = (try? c.decode(Bool.self, forKey: .autoSave)) ?? autoSave
        subfolder = (try? c.decode(SubfolderStyle.self, forKey: .subfolder)) ?? subfolder
        naming = (try? c.decode(NameStyle.self, forKey: .naming)) ?? naming
        cleanupDays = (try? c.decode(Int.self, forKey: .cleanupDays)) ?? cleanupDays
    }
}

public enum FileNaming {
    static func format(_ date: Date, _ pattern: String, _ zone: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = zone
        f.dateFormat = pattern
        return f.string(from: date)
    }

    /// Nama aplikasi aman dipakai sebagai nama file atau folder.
    public static func sanitize(_ raw: String) -> String {
        let bad = CharacterSet(charactersIn: "/:\\").union(.controlCharacters).union(.newlines)
        let joined = raw.components(separatedBy: bad).joined(separator: "-")
        let trimmed = joined.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return trimmed.isEmpty ? L("Lainnya") : String(trimmed.prefix(80))
    }

    public static func subfolder(_ style: SubfolderStyle, date: Date, app: String, zone: TimeZone = .current) -> String? {
        switch style {
        case .month: return format(date, "yyyy-MM", zone)
        case .day: return format(date, "yyyy-MM-dd", zone)
        case .app: return sanitize(app)
        case .none: return nil
        }
    }

    public static func baseName(_ style: NameStyle, date: Date, app: String, existing: [String], kind: MediaKind = .image, zone: TimeZone = .current) -> String {
        switch style {
        case .dateTime: return format(date, "yyyy-MM-dd HH.mm.ss", zone)
        case .appDate: return sanitize(app) + " " + format(date, "yyyy-MM-dd", zone)
        case .sequence:
            let stem = kind.stem
            var highest = 0
            for name in existing where name.hasPrefix(stem) {
                let digits = name.dropFirst(stem.count).prefix(while: { $0.isNumber })
                highest = max(highest, Int(digits) ?? 0)
            }
            return stem + String(format: "%04d", highest + 1)
        }
    }

    /// Contoh lokasi hasil untuk Settings.
    public static func example(_ settings: StorageSettings, root: URL, date: Date, app: String, zone: TimeZone = .current) -> String {
        var url = root
        if let sub = subfolder(settings.subfolder, date: date, app: app, zone: zone) { url.appendPathComponent(sub) }
        let base = baseName(settings.naming, date: date, app: app, existing: [], zone: zone)
        return url.appendingPathComponent(candidate(base, attempt: 1, ext: "png")).path
    }

    /// Percobaan pertama memakai nama asli, berikutnya "nama 2", "nama 3", dan seterusnya.
    public static func candidate(_ base: String, attempt: Int, ext: String) -> String {
        attempt <= 1 ? "\(base).\(ext)" : "\(base) \(attempt).\(ext)"
    }
}
