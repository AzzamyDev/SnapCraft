import AppKit
import AVFoundation
import ImageIO
import SnapCore
import UniformTypeIdentifiers

/// Alur simpan: Application Support dulu, baru folder user, supaya hasil tidak hilang.
@MainActor @Observable
final class ShotStore {
    private(set) var shots: [Shot] = []
    private(set) var thumbnails: [UUID: NSImage] = [:]
    /// Pesan untuk ditampilkan di panel, misalnya folder pilihan hilang.
    var notice: String?
    var settings: StorageSettings { didSet { persist(settings, "storage") } }
    private(set) var lastSaved: URL?
    /// Video yang sedang disalin ke folder; bisa lama jika tujuannya disk lain.
    private(set) var saving: Set<UUID> = []

    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private let library: ShotLibrary?
    @ObservationIgnored private let imageFiles: FileStore
    @ObservationIgnored private let videoFiles: FileStore
    @ObservationIgnored private let scrollFiles: FileStore
    @ObservationIgnored private let defaults: UserDefaults

    init(library folder: URL = URL.applicationSupportDirectory.appending(path: "SnapCraft/Panel"),
         output: URL = URL.picturesDirectory.appending(path: "SnapCraft"),
         videoOutput: URL = URL.moviesDirectory.appending(path: "SnapCraft"), defaults: UserDefaults = .standard) {
        self.defaults = defaults
        imageFiles = FileStore(defaultFolder: output)
        videoFiles = FileStore(defaultFolder: videoOutput)
        scrollFiles = FileStore(defaultFolder: output.appending(path: "Scroll"))
        settings = defaults.data(forKey: "storage").flatMap { try? JSONDecoder().decode(StorageSettings.self, from: $0) } ?? StorageSettings()
        do {
            library = try ShotLibrary(folder: folder)
        } catch {
            library = nil
            ErrorAlert.show(L("Penyimpanan cadangan tidak bisa dibuka"),
                            L("Screenshot tetap disimpan ke folder, tetapi tidak muncul di panel.\n\n\(error.localizedDescription)"))
        }
        try? FileManager.default.removeItem(at: Self.dragFolder)
        refresh()
        recoverVideos()
    }

    func shot(_ id: UUID?) -> Shot? { shots.first { $0.id == id } }

    private func refresh() {
        shots = library?.shots ?? []
        let ids = Set(shots.map(\.id))
        thumbnails = thumbnails.filter { ids.contains($0.key) }
        onChange()
    }

    private func persist<T: Encodable>(_ value: T, _ key: String) {
        do { defaults.set(try JSONEncoder().encode(value), forKey: key) } catch {
            ErrorAlert.show(L("Pengaturan tidak tersimpan"), error.localizedDescription)
        }
    }

    // MARK: Hasil baru

    /// Mengembalikan id jika hasil masuk ke panel.
    @discardableResult
    func store(_ image: CapturedImage, label: String, app: String, date: Date, kind: MediaKind = .image, alwaysSave: Bool = false) -> UUID? {
        let shot = Shot(date: date, label: label, app: app, width: image.width, height: image.height, kind: kind)
        notice = nil
        do {
            guard let library else { throw StoreError.folderMissing }
            try library.add(shot, png: image.png)
        } catch {
            // Tanpa salinan cadangan, hasil harus langsung ke folder walau simpan otomatis mati.
            storeWithoutBackup(image, shot: shot, reason: error)
            return nil
        }
        if settings.autoSave || alwaysSave { save(shot.id) }
        refresh()
        return shot.id
    }

    private func storeWithoutBackup(_ image: CapturedImage, shot: Shot, reason: Error) {
        do {
            let result = try files(shot.kind).save(.data(image.png), kind: shot.kind, settings: settings.scoped(to: shot.kind), date: shot.date, app: shot.app)
            lastSaved = result.url
            ErrorAlert.show(L("Screenshot tersimpan, tetapi tidak masuk panel"), L("Lokasi: \(result.url.path)\n\n\(reason.localizedDescription)"))
        } catch {
            rescue(image, shot: shot, error: error)
        }
    }

    /// Semua cara gagal: tawarkan lokasi lain sampai berhasil atau user sengaja menolak.
    private func rescue(_ image: CapturedImage, shot: Shot, error: Error) {
        var reason = error.localizedDescription
        while true {
            NSApp.activate()
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = L("Screenshot gagal disimpan")
            alert.informativeText = reason + L("\n\nTidak ada salinan lain. Pilih lokasi supaya hasil tidak hilang.")
            alert.addButton(withTitle: L("Simpan ke…"))
            alert.addButton(withTitle: L("Buang Screenshot"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.png]
            panel.nameFieldStringValue = FileNaming.baseName(.dateTime, date: shot.date, app: shot.app, existing: []) + ".png"
            guard panel.runModal() == .OK, let url = panel.url else { continue }
            do {
                try image.png.write(to: url, options: .withoutOverwriting)
                lastSaved = url
                return
            } catch CocoaError.fileWriteFileExists {
                reason = L("File \(url.lastPathComponent) sudah ada dan tidak ditimpa. Pilih nama lain.")
            } catch {
                reason = error.localizedDescription
            }
        }
    }

    // MARK: Aksi panel

    /// folder nil berarti folder dari Settings. Video disalin di latar belakang.
    @discardableResult
    func save(_ id: UUID, to folder: URL? = nil) -> Bool {
        guard let library, let shot = library.shots.first(where: { $0.id == id }), !saving.contains(id) else { return false }
        notice = nil
        let store = files(shot.kind), source = library.fileURL(shot)
        var options = settings.scoped(to: shot.kind)
        if folder != nil { options.subfolder = .none }
        if shot.kind == .video {
            saving.insert(id)
            Task { [options] in
                let result = await Self.writeLater(.file(source), shot: shot, to: folder, store: store, settings: options)
                saving.remove(id)
                finishSave(id, result)
            }
            return true
        }
        return finishSave(id, Result { try Self.write(.data(try Data(contentsOf: source)), shot: shot, to: folder, store: store, settings: options) })
    }

    private nonisolated static func write(_ content: FileContent, shot: Shot, to folder: URL?, store: FileStore, settings: StorageSettings) throws -> SaveResult {
        if let folder { return SaveResult(url: try store.write(content, kind: shot.kind, root: folder, settings: settings, date: shot.date, app: shot.app), usedFallback: false) }
        return try store.save(content, kind: shot.kind, settings: settings, date: shot.date, app: shot.app)
    }

    /// Di luar main thread, supaya salinan besar tidak menahan UI.
    private nonisolated static func writeLater(_ content: FileContent, shot: Shot, to folder: URL?, store: FileStore, settings: StorageSettings) async -> Result<SaveResult, Error> {
        Result { try write(content, shot: shot, to: folder, store: store, settings: settings) }
    }

    @discardableResult
    private func finishSave(_ id: UUID, _ result: Result<SaveResult, Error>) -> Bool {
        defer { refresh() }
        switch result {
        case .success(let saved):
            lastSaved = saved.url
            if saved.usedFallback { notice = L("Folder pilihan bermasalah. Disimpan ke folder default.") }
            do { try library?.markSaved(id, url: saved.url) } catch { notice = L("File tersimpan, tetapi catatannya gagal ditulis.") }
            return true
        case .failure(let error):
            notice = L("Belum tersimpan: \(error.localizedDescription)")
            return false
        }
    }

    /// Dipakai saat Quit supaya salinan video tidak terpotong.
    func waitForSaves() async {
        while !saving.isEmpty { try? await Task.sleep(for: .seconds(0.1)) }
    }

    // MARK: Rekaman

    /// Rekaman ditulis langsung ke Application Support supaya bagian yang ada tidak hilang.
    func mediaURL(_ id: UUID) -> URL? { shot(id).flatMap { library?.fileURL($0) } }
    func recordingURL(_ id: UUID) -> URL? { library?.mediaURL(id, .video) }

    /// Mengembalikan false jika filenya kosong atau tidak bisa diputar.
    func storeVideo(_ id: UUID, url: URL, label: String, app: String, date: Date) async -> Bool {
        guard let library, let info = await Self.videoInfo(url) else { return false }
        notice = nil
        do {
            try library.register(Shot(id: id, date: date, label: label, app: app, width: Int(info.size.width), height: Int(info.size.height), kind: .video, duration: info.duration))
        } catch {
            // File tetap ada di folder cadangan dan dipulihkan saat app dibuka lagi.
            ErrorAlert.show(L("Rekaman belum masuk panel"), L("Filenya aman di \(url.path).\n\n\(error.localizedDescription)"))
        }
        refresh()
        if settings.autoSave { save(id) }
        return true
    }

    nonisolated static func videoInfo(_ url: URL) async -> (size: CGSize, duration: Double)? {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let size = try? await track.load(.naturalSize), let duration = try? await asset.load(.duration),
              size.width > 0, duration.seconds.isFinite, duration.seconds > 0 else { return nil }
        return (size, duration.seconds)
    }

    /// Rekaman yang terputus karena crash dikembalikan ke panel jika masih bisa diputar.
    private func recoverVideos() {
        guard let library else { return }
        let lost = library.orphanVideos()
        guard !lost.isEmpty else { return }
        Task {
            var broken: [String] = []
            for (id, url) in lost {
                let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
                if let info = await Self.videoInfo(url) {
                    try? library.register(Shot(id: id, date: date, label: "Dipulihkan", app: "", width: Int(info.size.width), height: Int(info.size.height), kind: .video, duration: info.duration))
                } else {
                    // Diganti nama supaya peringatan hanya muncul sekali.
                    let kept = url.deletingLastPathComponent().appending(path: "rusak-\(id.uuidString).mp4")
                    if (try? FileManager.default.moveItem(at: url, to: kept)) != nil { broken.append(kept.path) }
                }
            }
            refresh()
            if !broken.isEmpty {
                ErrorAlert.show(L("Rekaman terakhir terputus"), L("Filenya tidak bisa diputar, tetapi tidak dihapus:\n") + broken.joined(separator: "\n"))
            }
        }
    }

    func copy(_ id: UUID) -> Bool {
        if shot(id)?.kind == .video {
            // Video disalin sebagai file, seperti menyalin dari Finder.
            guard let url = dragURL(id) else { return false }
            NSPasteboard.general.clearContents()
            return NSPasteboard.general.writeObjects([url as NSURL])
        }
        guard let library, let data = try? Data(contentsOf: library.imageURL(id)) else {
            notice = L("Gambar tidak bisa dibaca.")
            return false
        }
        NSPasteboard.general.clearContents()
        return NSPasteboard.general.setData(data, forType: .png)
    }

    /// Hilang dari panel saja. Hasil yang belum tersimpan masuk Trash, bukan langsung musnah.
    func removeFromPanel(_ id: UUID) {
        guard let library, let shot = shot(id) else { return }
        attempt(L("Gagal dihapus")) {
            if shot.hasSavedFile { try library.remove(id) } else { try library.discard(id, trash: Self.trash) }
        }
    }

    /// Kosongkan panel. File yang sudah tersimpan tetap di foldernya; yang belum masuk Trash.
    /// Hasil yang masih disalin dilewati. Mengembalikan jumlah yang masuk Trash.
    func clearPanel() -> Int {
        guard let library else { return 0 }
        notice = nil
        var trashed = 0, problem: Error?
        for shot in library.shots where !saving.contains(shot.id) {
            do {
                if shot.hasSavedFile { try library.remove(shot.id) } else { try library.discard(shot.id, trash: Self.trash); trashed += 1 }
            } catch { problem = error }
        }
        if let problem { notice = L("Sebagian gagal dibersihkan: \(problem.localizedDescription)") }
        refresh()
        return trashed
    }

    func trashFile(_ id: UUID) {
        guard let library, let path = shot(id)?.savedPath else { return }
        attempt(L("File gagal dipindah ke Trash")) {
            try Self.trash(URL(fileURLWithPath: path))
            try library.remove(id)
        }
    }

    private func attempt(_ title: String, _ work: () throws -> Void) {
        notice = nil
        do { try work() } catch { notice = "\(title): \(error.localizedDescription)" }
        refresh()
    }

    func reveal(_ url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            ErrorAlert.show(L("File tidak ditemukan"), L("\(url.path) sudah dipindah atau dihapus."))
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    static func trash(_ url: URL) throws { try FileManager.default.trashItem(at: url, resultingItemURL: nil) }

    /// Gambar penuh dan skalanya (piksel per titik) untuk editor.
    func fullImage(_ id: UUID) -> (CGImage, CGFloat)? {
        guard let url = library?.imageURL(id), let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else { return nil }
        let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let dpi = info?[kCGImagePropertyDPIWidth] as? CGFloat ?? 72
        return (image, max(1, (dpi / 72).rounded()))
    }

    // MARK: Drag

    private static let dragFolder = FileManager.default.temporaryDirectory.appending(path: "SnapCraft-drag")

    /// File untuk di-drag. Hasil yang belum disimpan disalin dulu supaya namanya terbaca dan aslinya aman.
    func dragURL(_ id: UUID) -> URL? {
        guard let library, let shot = shot(id) else { return nil }
        if shot.hasSavedFile, let path = shot.savedPath { return URL(fileURLWithPath: path) }
        let folder = Self.dragFolder.appending(path: id.uuidString)
        let url = folder.appending(path: FileNaming.baseName(.dateTime, date: shot.date, app: shot.app, existing: []) + "." + shot.kind.fileExtension)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: url.path) { try FileManager.default.copyItem(at: library.fileURL(shot), to: url) }
            return url
        } catch {
            notice = L("Tidak bisa di-drag: \(error.localizedDescription)")
            return nil
        }
    }

    // MARK: Thumbnail

    func loadThumbnail(_ id: UUID) async {
        guard thumbnails[id] == nil, let shot = shot(id), let url = library?.fileURL(shot),
              let image = await Self.thumbnail(url, shot.kind), self.shot(id) != nil else { return }
        thumbnails[id] = NSImage(cgImage: image, size: .zero)
    }

    private nonisolated static func thumbnail(_ url: URL, _ kind: MediaKind) async -> CGImage? {
        if kind == .video {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.maximumSize = CGSize(width: 480, height: 480)
            return try? await generator.image(at: .zero).image
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 480
        ] as CFDictionary)
    }

    // MARK: Waktu

    func expire(after seconds: TimeInterval) {
        guard let library else { return }
        let old = library.expired(after: seconds, now: Date())
        guard !old.isEmpty else { return }
        attempt(L("Panel gagal dibersihkan")) { try old.forEach { try library.remove($0) } }
    }

    func cleanup() { library?.cleanup(days: settings.cleanupDays, now: Date(), trash: Self.trash) }

    // MARK: Folder

    private func files(_ kind: MediaKind) -> FileStore {
        switch kind {
        case .image: return imageFiles
        case .video: return videoFiles
        case .scroll: return scrollFiles
        }
    }

    /// Folder pilihan yang masih ada, atau nil jika memakai default atau folder hilang.
    private func chosenFolder(_ kind: MediaKind) -> URL? { settings.scoped(to: kind).folderBookmark.flatMap(FileStore.resolve) }
    func usesCustomFolder(_ kind: MediaKind) -> Bool { settings.scoped(to: kind).folderBookmark != nil }
    func folderMissing(_ kind: MediaKind) -> Bool { usesCustomFolder(kind) && chosenFolder(kind) == nil }
    func effectiveFolder(_ kind: MediaKind) -> URL { chosenFolder(kind) ?? files(kind).defaultFolder }

    /// nil = kembali ke folder default.
    func chooseFolder(_ url: URL?, for kind: MediaKind) {
        do {
            settings[kind] = try url?.bookmarkData()
        } catch {
            ErrorAlert.show(L("Folder tidak bisa dipakai"), error.localizedDescription)
        }
    }

    func openFolder(_ kind: MediaKind) {
        do {
            let folder = effectiveFolder(kind)
            if chosenFolder(kind) == nil { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
            NSWorkspace.shared.open(folder)
        } catch {
            ErrorAlert.show(L("Folder tidak bisa dibuka"), error.localizedDescription)
        }
    }

    static func pickFolder(message: String, start: URL?) -> URL? {
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = start
        panel.message = message
        panel.prompt = L("Pilih")
        return panel.runModal() == .OK ? panel.url : nil
    }
}
