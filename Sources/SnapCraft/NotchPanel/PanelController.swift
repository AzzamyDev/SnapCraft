import AppKit
import SnapCore
import SwiftUI

@MainActor
final class PanelController {
    let state: PanelState
    private let store: ShotStore
    var onEdit: (UUID) -> Void = { _ in }
    /// Jumlah hasil yang belum disimpan dan masuk Trash, layar panel.
    var onCleared: (Int, CGDirectDisplayID) -> Void = { _, _ in }
    private let preferences: PanelPreferences
    private let panel = NotchWindow()
    let preview = PreviewController()
    private var displayID: CGDirectDisplayID
    private var isHovering = false
    /// Selama merekam, notch dipakai kontrol rekaman. Hasil tetap tercatat dan tampil lagi sesudahnya.
    var isSuspended = false {
        didSet {
            guard isSuspended != oldValue else { return }
            if isSuspended { preview.close() }
            place(open: state.isOpen)
        }
    }
    private(set) var isDragging = false
    /// Ditutup user: tetap tersembunyi sampai ada hasil baru atau dibuka dari menu.
    private var isDismissed = false
    private var pending: Task<Void, Never>?
    private var copied: Task<Void, Never>?
    private var reading: Task<Void, Never>?
    private var ticker: Task<Void, Never>?

    init(store: ShotStore, preferences: PanelPreferences) {
        self.store = store
        self.preferences = preferences
        let screen = NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens[0]
        displayID = screen.displayID
        state = PanelState(layout: screen.notchLayout)
        let host = PanelHost(rootView: AnyView(PanelView(state: state, store: store, controller: self)))
        host.onHover = { [weak self] in self?.hover($0) }
        panel.contentView = host
        panel.onKey = { [weak self] in self?.handleKey($0) ?? false }
        preview.onKey = { [weak self] in self?.handleKey($0) ?? false }
        preview.onClose = { [weak self] in
            guard let self else { return }
            self.hover(self.panel.frame.contains(NSEvent.mouseLocation))
        }
        store.onChange = { [weak self] in self?.sync() }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        sync()
        startTicker()
    }

    // MARK: Tampil

    /// Setelah capture: langsung terbuka, atau ringkas jika user memilih begitu.
    func present(_ id: UUID, on display: CGDirectDisplayID) {
        preview.close()
        isDismissed = false
        displayID = display
        relayout()
        state.selected = id
        state.isConfirmingDelete = false
        setOpen(!preferences.compactFirst)
    }

    func setOpen(_ open: Bool) {
        pending?.cancel()
        if !open { state.isConfirmingDelete = false; preview.close() }
        guard state.isOpen != open else { place(open: open); return }
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        // Window membesar dulu, mengecil belakangan, supaya animasi tidak terpotong.
        if open { place(open: true) }
        state.isOpen = open
        guard !open else { return }
        if reduce { place(open: false); return }
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.35))
            if !Task.isCancelled { self?.place(open: false) }
        }
    }

    /// Dibuka dari menu: panel menerima keyboard sampai Esc.
    func openForKeyboard() {
        guard !store.shots.isEmpty, !isSuspended else { return }
        isDismissed = false
        setOpen(true)
        panel.makeKey()
    }

    /// Sembunyikan panel tanpa menghapus isinya.
    func dismiss() {
        pending?.cancel()
        preview.close()
        isDismissed = true
        state.isOpen = false
        state.isConfirmingDelete = false
        panel.orderOut(nil)
    }

    private func place(open: Bool) {
        guard !store.shots.isEmpty, !isSuspended, !isDismissed else { panel.orderOut(nil); return }
        panel.setFrame(state.layout.frame(open: open), display: true)
        panel.orderFrontRegardless()
        NotchSpace.join(panel)
    }

    private func sync() {
        if let id = preview.shown, store.shot(id) == nil { preview.close() }
        if store.shots.isEmpty {
            pending?.cancel()
            state.isOpen = false
            state.selected = nil
            state.isConfirmingDelete = false
            panel.orderOut(nil)
            return
        }
        if store.shot(state.selected) == nil { state.selected = store.shots.first?.id; state.isConfirmingDelete = false }
        if !panel.isVisible { place(open: state.isOpen) }
    }

    @objc private func screensChanged() { relayout(); place(open: state.isOpen) }

    private func relayout() {
        guard let screen = NSScreen.screens.first(where: { $0.displayID == displayID }) ?? NSScreen.main else { return }
        displayID = screen.displayID
        state.layout = screen.notchLayout
    }

    func hover(_ inside: Bool) {
        isHovering = inside
        guard preferences.compactFirst else { return }
        if inside { setOpen(true); return }
        guard state.isOpen else { return }
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.5))
            guard let self, !Task.isCancelled, !self.isHovering, !self.isDragging, !self.panel.isKeyWindow, self.preview.shown == nil, !self.state.isConfirmingDelete else { return }
            self.setOpen(false)
        }
    }

    // MARK: Aksi

    func select(_ id: UUID) {
        state.selected = id
        state.isConfirmingDelete = false
        state.justCopied = false
        state.justCopiedText = false
        if preview.shown != nil, preview.shown != id { showPreview() }
    }

    /// Klik thumbnail: pilih dan tampilkan besar. Klik lagi untuk menutup.
    func click(_ id: UUID) {
        select(id)
        togglePreview()
    }

    private func togglePreview() {
        if preview.shown == state.selected { preview.close() } else { showPreview() }
    }

    private func showPreview() {
        guard let shot = store.shot(state.selected), let url = store.mediaURL(shot.id),
              let screen = NSScreen.screens.first(where: { $0.displayID == displayID }) ?? NSScreen.main else { return }
        if !preview.show(shot, url: url, on: screen, below: state.layout.frame(open: true).minY) { store.notice = L("File hasil ini tidak bisa dibaca.") }
    }

    func copySelected() {
        guard let id = state.selected, store.copy(id) else { return }
        flash(text: false)
    }

    /// Salin teks di dalam screenshot yang dipilih.
    func copyText() {
        guard !state.isReadingText, let id = state.selected, let shot = store.shot(id), shot.kind != .video, let url = store.mediaURL(id) else { return }
        state.isReadingText = true
        store.notice = nil
        reading = Task { [weak self] in
            let result: Result<String, Error>
            do { result = .success(try await TextRecognizer.recognize(try Data(contentsOf: url))) } catch { result = .failure(error) }
            guard let self else { return }
            self.state.isReadingText = false
            switch result {
            case .failure(let error): self.store.notice = L("Teks gagal dibaca: \(error.localizedDescription)")
            case .success(let text) where TextRecognizer.copy(text): if self.state.selected == id { self.flash(text: true) }
            case .success(let text): self.store.notice = text.isEmpty ? L("Tidak ada teks di gambar ini.") : L("Teks gagal disalin.")
            }
        }
    }

    private func flash(text: Bool) {
        state.justCopied = !text
        state.justCopiedText = text
        copied?.cancel()
        copied = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            self?.state.justCopied = false
            self?.state.justCopiedText = false
        }
    }

    /// Klik = folder default; Option = pilih folder; sudah tersimpan = tampilkan di Finder.
    func saveSelected(chooseFolder: Bool) {
        guard let id = state.selected, let shot = store.shot(id) else { return }
        if chooseFolder {
            if let folder = ShotStore.pickFolder(message: L("Pilih folder untuk hasil ini."), start: store.effectiveFolder(shot.kind)) { store.save(id, to: folder) }
        } else if shot.hasSavedFile, let path = shot.savedPath {
            store.reveal(URL(fileURLWithPath: path))
        } else {
            store.save(id)
        }
    }

    func editSelected() {
        guard let id = state.selected, let shot = store.shot(id) else { return }
        preview.close()
        if shot.kind == .video { playSelected(); return }
        setOpen(false)
        onEdit(id)
    }

    func playSelected() {
        guard let id = state.selected, let url = store.dragURL(id) else { return }
        if !NSWorkspace.shared.open(url) { store.notice = L("Tidak ada app untuk memutar video ini.") }
    }

    func clear() {
        state.isConfirmingDelete = false
        let trashed = store.clearPanel()
        if store.shots.isEmpty { onCleared(trashed, displayID) }
    }

    func deleteSelected() {
        guard let id = state.selected, let shot = store.shot(id) else { return }
        if shot.hasSavedFile { state.isConfirmingDelete = true } else { remove(id, file: false) }
    }

    func confirmDelete(file: Bool) {
        guard let id = state.selected else { return }
        remove(id, file: file)
    }

    private func remove(_ id: UUID, file: Bool) {
        let index = store.shots.firstIndex { $0.id == id } ?? 0
        state.isConfirmingDelete = false
        if file { store.trashFile(id) } else { store.removeFromPanel(id) }
        if store.shot(id) == nil, !store.shots.isEmpty { state.selected = store.shots[min(index, store.shots.count - 1)].id }
    }

    func dragging(_ on: Bool) {
        isDragging = on
        if !on { hover(panel.frame.contains(NSEvent.mouseLocation)) }
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let command = event.modifierFlags.contains(.command), option = event.modifierFlags.contains(.option)
        switch event.keyCode {
        case 53:
            if state.isConfirmingDelete { state.isConfirmingDelete = false } else if preview.shown != nil { preview.close() } else {
                setOpen(false)
                // Kembalikan keyboard ke app yang aktif.
                panel.orderOut(nil)
                panel.orderFrontRegardless()
        NotchSpace.join(panel)
            }
        case 49: togglePreview()
        case 123: step(-1)
        case 124: step(1)
        case 36, 76: if state.isConfirmingDelete { confirmDelete(file: false) } else { copySelected() }
        case 51 where option, 117 where option: clear()
        case 51, 117: if state.isConfirmingDelete, command { confirmDelete(file: true) } else { deleteSelected() }
        case 8 where command: copySelected()
        case 14 where command: editSelected()
        case 17 where command: copyText()
        case 1 where command: saveSelected(chooseFolder: option)
        default: return false
        }
        return true
    }

    private func step(_ delta: Int) {
        guard let i = store.shots.firstIndex(where: { $0.id == state.selected }) else { return }
        select(store.shots[max(0, min(store.shots.count - 1, i + delta))].id)
    }

    // MARK: Batas waktu

    private func startTicker() {
        ticker = Task { [weak self] in
            var lastCleanup = Date.distantPast
            while !Task.isCancelled {
                guard let self else { return }
                if Date().timeIntervalSince(lastCleanup) > 6 * 3600 { self.store.cleanup(); lastCleanup = Date() }
                // Jangan menghilangkan hasil yang sedang dipakai.
                if let seconds = self.preferences.retention.seconds, !self.isHovering, !self.isDragging, !self.panel.isKeyWindow, self.preview.shown == nil, !self.state.isReadingText {
                    self.store.expire(after: seconds)
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

extension NSScreen {
    var notchLayout: NotchLayout {
        NotchLayout(screen: frame, menuBarHeight: frame.maxY - visibleFrame.maxY, safeTop: safeAreaInsets.top,
                    left: auxiliaryTopLeftArea, right: auxiliaryTopRightArea)
    }
}

final class NotchWindow: NSPanel {
    var onKey: ((NSEvent) -> Bool)?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = L("Hasil SnapCraft")
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    /// macOS biasanya menggeser window yang menutupi menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, onKey?(event) == true { return }
        super.sendEvent(event)
    }
}

final class PanelHost: NSHostingView<AnyView> {
    var onHover: (Bool) -> Void = { _ in }
    private let hoverTracker = HoverTracker()

    required init(rootView: AnyView) {
        super.init(rootView: rootView)
        // Area notch dihitung sendiri, dan ukuran window diatur PanelController.
        safeAreaRegions = []
        sizingOptions = []
        hoverTracker.onHover = { [weak self] in self?.onHover($0) }
        // onHover SwiftUI tidak dijamin jalan saat app tidak aktif.
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: hoverTracker))
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override var needsPanelToBecomeKey: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class HoverTracker: NSResponder {
    var onHover: (Bool) -> Void = { _ in }
    override func mouseEntered(with event: NSEvent) { onHover(true) }
    override func mouseExited(with event: NSEvent) { onHover(false) }
}
