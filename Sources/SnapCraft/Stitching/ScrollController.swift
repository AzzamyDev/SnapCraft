import AppKit
import ScreenCaptureKit
import SnapCore

@MainActor @Observable
final class ScrollController {
    enum State { case idle, starting, running, finishing }

    private(set) var state = State.idle { didSet { onStateChange() } }
    private(set) var rows = 0
    private(set) var isLost = false { didSet { if isLost != oldValue { lostChanged() } } }
    @ObservationIgnored private(set) var target: CaptureTarget?
    @ObservationIgnored var onStateChange: () -> Void = {}
    @ObservationIgnored var onStored: (UUID, CGDirectDisplayID) -> Void = { _, _ in }
    @ObservationIgnored var onNeedsPermission: () -> Void = {}

    @ObservationIgnored private let store: ShotStore
    @ObservationIgnored private var session: ScrollSession?
    @ObservationIgnored private var frame: NSPanel?
    @ObservationIgnored private var bar: NSPanel?
    @ObservationIgnored private var display = CGMainDisplayID()
    @ObservationIgnored private var firstRows = 0
    @ObservationIgnored private var isCancelled = false
    /// Minta selesai datang sebelum stream siap.
    @ObservationIgnored private var finishRequested = false
    @ObservationIgnored private var waiters: [CheckedContinuation<Void, Never>] = []

    init(store: ShotStore) {
        self.store = store
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    var isActive: Bool { state != .idle }

    func start(_ selection: Selection, app: String, display: CGDirectDisplayID) {
        guard !isActive else { return }
        self.display = display
        target = selection.target
        rows = 0
        firstRows = 0
        isLost = false
        isCancelled = false
        finishRequested = false
        placeBar()
        if case .display(_, let rect?) = selection.target { frame = NSPanel.areaFrame(rect, display: display, color: Theme.accent) }
        state = .starting
        Task { await run(selection.target, app: app) }
    }

    /// Selesai dan simpan.
    func finish() {
        guard isActive, state != .finishing else { return }
        finishRequested = true
        if state == .running { close() }
    }

    /// Buang tanpa menyimpan.
    func cancel() {
        guard isActive, state != .finishing else { return }
        isCancelled = true
        finish()
    }

    /// Dipakai saat Quit.
    func finishAndWait() async {
        guard isActive else { return }
        finish()
        await withCheckedContinuation { waiters.append($0) }
    }

    private func close() {
        state = .finishing
        if let session { Task { await session.stop() } }
    }

    private func run(_ target: CaptureTarget, app: String) async {
        let session = ScrollSession()
        self.session = session
        var notes: [String] = [], image: CapturedImage?, failure: Error?
        do {
            try await session.start(target)
            if finishRequested { close() } else { state = .running }
            for await event in session.events {
                switch event {
                case .progress(let rows, let isLost):
                    if firstRows == 0 { firstRows = rows }
                    if self.rows != rows { self.rows = rows }
                    self.isLost = isLost
                case .full:
                    notes.append(L("Batas panjang tercapai. Lanjutkan sisanya sebagai capture baru."))
                    if state == .running { close() }
                case .interrupted(let error):
                    if (error as? SCStreamError)?.code != .userStopped { notes.append(L("Berhenti lebih awal: \(error.localizedDescription)")) }
                    if state == .running { close() }
                }
            }
            if !isCancelled {
                let outcome = try await session.finish()
                if outcome.isLost { notes.append(L("Scroll terlalu cepat. Hanya bagian yang tersambung yang disimpan.")) }
                // Selesai ditekan sebelum frame pertama datang: tetap ambil satu layar.
                if let done = outcome.image { image = done } else { image = try await ScreenCapturer.capture(target) }
                if notes.isEmpty, let image, image.height <= max(firstRows, 1) || firstRows == 0 { notes.append(L("Tidak ada scroll yang terdeteksi, jadi hanya satu layar.")) }
            }
        } catch {
            await session.stop()
            failure = error
        }
        self.session = nil
        for panel in [frame, bar] { panel?.orderOut(nil) }
        frame = nil
        bar = nil

        var stored: UUID?
        if let image {
            ShutterSound.play()
            stored = store.store(image, label: "Scroll", app: app, date: Date(), kind: .scroll)
            // Pesan soal folder dari penyimpanan tidak boleh tertutup.
            if !notes.isEmpty { store.notice = ([store.notice].compactMap { $0 } + notes).joined(separator: " ") }
        }
        self.target = nil
        state = .idle
        waiters.forEach { $0.resume() }
        waiters = []
        if let stored { onStored(stored, display) }
        guard let failure, !isCancelled else { return }
        if (failure as? SCStreamError)?.code == .userDeclined { onNeedsPermission() } else {
            ErrorAlert.show(L("Scrolling capture gagal"), failure.localizedDescription)
        }
    }

    private func lostChanged() {
        frame?.contentView?.layer?.borderColor = (isLost ? Theme.recording : Theme.accent).cgColor
        guard isLost else { return }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: L("Terlalu cepat. Scroll balik sedikit."), .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    private func placeBar() {
        guard let screen = NSScreen.screens.first(where: { $0.displayID == display }) ?? NSScreen.main else { return }
        bar?.orderOut(nil)
        bar = NotchBarPanel(ScrollBar(scroller: self, layout: screen.notchLayout), frame: screen.notchLayout.scrollFrame, title: L("Kontrol scrolling capture"))
        bar?.orderFrontRegardless()
        if let bar { NotchSpace.join(bar) }
    }

    @objc private func screensChanged() { if bar != nil { placeBar() } }
}
