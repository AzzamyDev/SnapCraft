import AVFoundation

/// Menyambung bagian rekaman yang terpisah karena dijeda, tanpa encode ulang.
enum VideoJoiner {
    enum Failure: Error { case unreadable, incomplete }

    /// Bagian asli tidak disentuh. `destination` hanya terisi jika hasilnya utuh.
    static func join(_ parts: [URL], to destination: URL) async throws {
        let movie = AVMutableComposition()
        guard let track = movie.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw Failure.unreadable }
        // Track tidak menahan asetnya; tanpa ini penyambungan gagal dengan -12780.
        let assets = parts.map { AVURLAsset(url: $0) }
        defer { withExtendedLifetime(assets) {} }
        for asset in assets {
            guard let source = try await asset.loadTracks(withMediaType: .video).first else { throw Failure.unreadable }
            try track.insertTimeRange(try await source.load(.timeRange), of: source, at: movie.duration)
        }
        guard let export = AVAssetExportSession(asset: movie, presetName: AVAssetExportPresetPassthrough) else { throw Failure.unreadable }
        let draft = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: draft) }
        try await export.export(to: draft, as: .mp4)
        let duration = try await AVURLAsset(url: draft).load(.duration).seconds
        guard duration > movie.duration.seconds - 0.5 else { throw Failure.incomplete }
        try FileManager.default.moveItem(at: draft, to: destination)
    }
}
