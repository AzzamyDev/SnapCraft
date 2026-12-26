import AppKit
import ScreenCaptureKit
import SnapCore

@MainActor @Observable
final class RecordingPreferences {
    var fps: Int { didSet { defaults.set(fps, forKey: "recordingFPS") } }
    var showsCursor: Bool { didSet { defaults.set(showsCursor, forKey: "recordingCursor") } }
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        fps = defaults.integer(forKey: "recordingFPS") == 30 ? 30 : 60
        showsCursor = defaults.object(forKey: "recordingCursor") as? Bool ?? true
    }
}

@MainActor @Observable
final class RecordingController {
    enum State { case idle, starting, recording(since: Date), pausing, paused, stopping }
    /// Satu file video. Rekaman yang dijeda terdiri dari beberapa bagian, masing-masing bisa dipulihkan sendiri.
    private struct Part { let id: UUID, url: URL }

    private(set) var state = State.idle { didSet { updateFrame(); onStateChange() } }
    /// Durasi semua bagian yang sudah selesai.
    private var recorded = 0.0
    @ObservationIgnored var onStateChange: () -> Void = {}
    @ObservationIgnored var onStored: (UUID, CGDirectDisplayID) -> Void = { _, _ in }
    @ObservationIgnored var onNeedsPermission: () -> Void = {}

    @ObservationIgnored private let store: ShotStore
    @ObservationIgnored private let preferences: RecordingPreferences
    @ObservationIgnored private var session: RecorderSession?
    @ObservationIgnored private var frame: NSPanel?
    @ObservationIgnored private(set) var bar: NSPanel?
    @ObservationIgnored private var barDisplay = CGMainDisplayID()
    @ObservationIgnored private var stopRequested = false
    @ObservationIgnored private var resumeSignal: CheckedContinuation<Void, Never>?
    @ObservationIgnored private var waiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private var watchdog: Task<Void, Never>?

    init(store: ShotStore, preferences: RecordingPreferences) {
        self.store = store
        self.preferences = preferences
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    var isActive: Bool { if case .idle = state { return false } else { return true } }
    var isPaused: Bool { if case .paused = state { return true } else { return false } }
    var canTogglePause: Bool {
        switch state {
        case .recording, .paused: return true
        default: return false
        }
    }
    /// Waktu yang benar-benar terekam; berhenti berjalan selama jeda.
    var elapsed: Double { if case .recording(let since) = state { return recorded + Date().timeIntervalSince(since) } else { return recorded } }

    func start(_ selection: Selection, app: String, display: CGDirectDisplayID) {
        guard !isActive else { return }
        guard store.recordingURL(UUID()) != nil else {
            ErrorAlert.show(L("Rekaman tidak bisa dimulai"), L("Folder penyimpanan cadangan tidak bisa dibuka."))
            return
        }
        stopRequested = false
        recorded = 0
        showPanels(selection.target, display: display)
        state = .starting
        Task {
            let (parts, problem) = await record(selection.target)
            await finish(parts, label: "Rekaman " + selection.mode.label.lowercased(), app: app, display: display, problem: problem)
        }
    }

    /// Satu putaran per bagian; jeda menutup bagian yang berjalan dan Lanjut membuka yang baru.
    private func record(_ target: CaptureTarget) async -> ([Part], Error?) {
        // Setelan dikunci di awal supaya semua bagian sama.
        let fps = preferences.fps, showsCursor = preferences.showsCursor
        var parts: [Part] = [], format: VideoFormat?
        while true {
            let id = UUID()
            guard let url = store.recordingURL(id) else { return (parts, CocoaError(.fileNoSuchFile)) }
            let session = RecorderSession()
            self.session = session
            parts.append(Part(id: id, url: url))
            var problem: Error?
            do {
                format = try await session.start(target, to: url, fps: fps, showsCursor: showsCursor, format: format)
                problem = await follow(session)
            } catch {
                problem = error
            }
            watchdog?.cancel()
            self.session = nil
            guard problem == nil, !stopRequested, case .pausing = state else { return (parts, problem) }
            state = .paused
            await withCheckedContinuation { resumeSignal = $0 }
            if stopRequested { return (parts, nil) }
        }
    }

    /// Menunggu sampai file selesai ditulis. Mengembalikan error jika berhenti bukan karena user.
    private func follow(_ session: RecorderSession) async -> Error? {
        var problem: Error?
        for await event in session.events {
            switch event {
            case .started:
                if case .starting = state { state = .recording(since: Date()) }
                if stopRequested { close(session, as: .stopping) }
            case .finished:
                return problem
            case .failed(let error):
                return problem ?? error
            case .interrupted(let error):
                // Dihentikan lewat menu privasi macOS sama saja dengan Stop.
                if (error as? SCStreamError)?.code != .userStopped { problem = error }
                recorded = elapsed
                state = .stopping
                startWatchdog(session)
            }
        }
        // events ditutup watchdog: sistem tidak pernah mengirim tanda selesai.
        return problem
    }

    func stop() {
        guard isActive, !stopRequested else { return }
        stopRequested = true
        switch state {
        case .recording: if let session { close(session, as: .stopping) }
        case .pausing: state = .stopping
        case .paused:
            state = .stopping
            wake()
        case .idle, .starting, .stopping: break
        }
    }

    func togglePause() {
        guard !stopRequested else { return }
        switch state {
        case .recording: if let session { close(session, as: .pausing) }
        case .paused:
            state = .starting
            wake()
        default: break
        }
    }

    private func wake() {
        resumeSignal?.resume()
        resumeSignal = nil
    }

    /// Tutup bagian yang sedang direkam, untuk jeda atau berhenti.
    private func close(_ session: RecorderSession, as next: State) {
        guard case .recording(let since) = state else { return }
        // Di bawah satu detik bisa hanya ada satu frame berdurasi 0, yang tidak bisa diputar.
        let length = Date().timeIntervalSince(since)
        recorded += max(1, length)
        state = next
        startWatchdog(session)
        Task {
            if length < 1 { try? await Task.sleep(for: .seconds(1 - length)) }
            // Error di sini berarti stream sudah berhenti; hasilnya tetap diperiksa di finish().
            do { try await session.stop() } catch { NSLog("SnapCraft: stopCapture: \(error)") }
        }
    }

    private func startWatchdog(_ session: RecorderSession) {
        watchdog?.cancel()
        watchdog = Task {
            try? await Task.sleep(for: .seconds(20))
            if !Task.isCancelled { session.giveUp() }
        }
    }

    private func finish(_ parts: [Part], label: String, app: String, display: CGDirectDisplayID, problem: Error?) async {
        if case .stopping = state {} else { state = .stopping }
        var playable: [Part] = []
        for part in parts where await ShotStore.videoInfo(part.url) != nil { playable.append(part) }
        let broken = parts.filter { part in !playable.contains { $0.id == part.id } && FileManager.default.fileExists(atPath: part.url.path) }

        var notes: [String] = []
        if let problem { notes.append(L("Rekaman berhenti lebih awal: \(problem.localizedDescription)")) }
        if problem == nil, !broken.isEmpty { notes.append(L("Sebagian rekaman tidak bisa diputar.")) }

        var results = playable
        if playable.count > 1, let joined = await join(playable) {
            results = [joined]
        } else if playable.count > 1 {
            notes.append(L("Rekaman tersimpan sebagai \(playable.count) bagian karena tidak bisa digabung."))
        }
        var stored: [UUID] = []
        // Waktu selesai, bukan mulai: batas waktu panel dihitung dari sini.
        for part in results where await store.storeVideo(part.id, url: part.url, label: label, app: app, date: Date()) { stored.append(part.id) }
        // Bagian asli baru dihapus setelah hasil gabungannya terbukti bisa dibaca dan tercatat.
        if playable.count > 1, results.count == 1, stored.count == 1 {
            for part in playable { try? FileManager.default.removeItem(at: part.url) }
        }

        for panel in [frame, bar] { panel?.orderOut(nil) }
        frame = nil
        bar = nil
        state = .idle
        waiters.forEach { $0.resume() }
        waiters = []

        if !stored.isEmpty {
            if !notes.isEmpty { store.notice = notes.joined(separator: " ") }
            stored.forEach { onStored($0, display) }
        } else if (problem as? SCStreamError)?.code == .userDeclined {
            onNeedsPermission()
        } else {
            let kept = broken.isEmpty ? "" : L("\n\nFile mentahnya disimpan di:\n") + broken.map(\.url.path).joined(separator: "\n")
            ErrorAlert.show(L("Rekaman gagal"), (problem?.localizedDescription ?? L("Tidak ada gambar yang terekam. Mungkin terlalu singkat.")) + kept)
        }
    }

    private func join(_ parts: [Part]) async -> Part? {
        let id = UUID()
        guard let url = store.recordingURL(id) else { return nil }
        do {
            try await VideoJoiner.join(parts.map(\.url), to: url)
            return Part(id: id, url: url)
        } catch {
            NSLog("SnapCraft: gabung rekaman: \(error)")
            return nil
        }
    }

    /// Dipakai saat Quit: rekaman diselesaikan dan disimpan dulu.
    func stopAndWait() async {
        guard isActive else { return }
        stop()
        await withCheckedContinuation { waiters.append($0) }
    }

    /// Kontrol di notch, ditambah bingkai penanda jika yang direkam sebuah area. Keduanya tidak ikut terekam.
    private func showPanels(_ target: CaptureTarget, display: CGDirectDisplayID) {
        barDisplay = display
        placeBar()
        if case .display(_, let rect?) = target { frame = .areaFrame(rect, display: display, color: Theme.recording) }
    }

    private func placeBar() {
        guard let screen = NSScreen.screens.first(where: { $0.displayID == barDisplay }) ?? NSScreen.main else { return }
        bar?.orderOut(nil)
        bar = NotchBarPanel(RecordingBar(recorder: self, layout: screen.notchLayout), frame: screen.notchLayout.recordingFrame, title: L("Kontrol rekaman"))
        bar?.orderFrontRegardless()
        if let bar { NotchSpace.join(bar) }
    }

    @objc private func screensChanged() { if bar != nil { placeBar() } }

    private func updateFrame() {
        frame?.contentView?.layer?.borderColor = (isPaused ? Theme.accent : Theme.recording).cgColor
    }
}
