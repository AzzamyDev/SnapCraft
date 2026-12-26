import AppKit
import SnapCore
import SwiftUI

@main
enum SnapCraftApp {
    @MainActor private static let delegate = AppDelegate()

    @MainActor static func main() {
        LanguagePreference.applySaved()
        OCRHelper.runIfRequested()
        BackgroundCursor.allow()
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem!
    private var model: AppModel!
    private var store: ShotStore!
    private var capture: CaptureController!
    private var recorder: RecordingController!
    private var scroller: ScrollController!
    private let recordingPreferences = RecordingPreferences()
    private let language = LanguagePreference()
    private let menu = NSMenu()
    private let toast = NotchToast()
    private var clock: Timer?
    private var panel: PanelController!
    private var editor: EditorController!
    private let preferences = PanelPreferences()
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        store = ShotStore()
        capture = CaptureController(store: store)
        capture.onNeedsPermission = { [weak self] in
            ScreenPermission.request()
            self?.showSettings()
        }
        panel = PanelController(store: store, preferences: preferences)
        editor = EditorController(store: store)
        editor.onSaved = { [weak self] id, display in self?.panel.present(id, on: display) }
        panel.onEdit = { [weak self] in self?.editor.open($0) }
        panel.onCleared = { [weak self] trashed, display in
            self?.toast.show(L("Panel dibersihkan"), detail: trashed == 0 ? L("File yang tersimpan tetap di foldernya.") : L("\(trashed) hasil yang belum disimpan ada di Trash."),
                             symbol: "checkmark.circle.fill", on: display)
        }
        recorder = RecordingController(store: store, preferences: recordingPreferences)
        recorder.onNeedsPermission = capture.onNeedsPermission
        recorder.onStored = { [weak self] id, display in self?.panel.present(id, on: display) }
        recorder.onStateChange = { [weak self] in
            guard let self else { return }
            self.updateNotch()
            self.updateStatusItem()
        }
        scroller = ScrollController(store: store)
        scroller.onNeedsPermission = capture.onNeedsPermission
        scroller.onStored = capture.onStored
        scroller.onStateChange = { [weak self] in self?.updateNotch() }
        capture.onScroll = { [weak self] in self?.scroller.start($0, app: $1, display: $2) }
        toast.recordingBar = { [weak self] in self?.recorder.bar }
        toast.onVisibleChange = { [weak self] in self?.updateNotch() }
        capture.onSlowText = { [weak self] in
            self?.toast.show(L("Membaca teks"), detail: L("Area besar butuh beberapa detik."), symbol: "text.viewfinder", on: $0, stays: true)
        }
        capture.onText = { [weak self] in self?.showText($0, on: $1) }
        capture.onRecord = { [weak self] in self?.recorder.start($0, app: $1, display: $2) }
        capture.onStored = { [weak self] id, display in
            self?.toast.hide()
            self?.panel.present(id, on: display)
            NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                 userInfo: [.announcement: L("Screenshot masuk ke panel"), .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        }
        model = AppModel { [weak self] in self?.perform($0) }
        NSApp.mainMenu = makeMainMenu()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "SnapCraft")
        menu.delegate = self
        statusItem.menu = menu

        if !model.hasPermission || !UserDefaults.standard.bool(forKey: "didOnboard") {
            UserDefaults.standard.set(true, forKey: "didOnboard")
            showSettings()
        }
    }

    /// Membuka app lagi dari Finder menampilkan Settings, karena tidak ada ikon Dock.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard editor.confirmQuit() else { return .terminateCancel }
        guard recorder.isActive || scroller.isActive || !store.saving.isEmpty else { return .terminateNow }
        // Rekaman, scroll, dan salinannya diselesaikan dulu supaya filenya utuh.
        Task {
            await recorder.stopAndWait()
            await scroller.finishAndWait()
            await store.waitForSaves()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    private func perform(_ action: HotKeyAction) {
        // Capture lain akan mengganggu scroll yang sedang berjalan.
        if scroller.isActive {
            if action == .scroll { scroller.finish() } else { NSSound.beep() }
            return
        }
        switch action {
        case .fullScreen: capture.captureFullScreen()
        case .area: capture.select(.area, showsToolbar: false)
        case .toolbar:
            if recorder.isActive { recorder.stop() } else { capture.select(.area, showsToolbar: true) }
        case .text: capture.select(.area, showsToolbar: false, purpose: .text)
        case .scroll:
            // Kontrol keduanya memakai notch yang sama.
            guard !recorder.isActive else { NSSound.beep(); return }
            capture.select(.area, showsToolbar: false, purpose: .scroll)
        }
    }

    /// Notch dipakai bergantian: kontrol rekaman dan pemberitahuan mendahului panel hasil.
    private func updateNotch() { panel.isSuspended = recorder.isActive || scroller.isActive || toast.isVisible }

    private func showText(_ result: Result<String, Error>, on display: CGDirectDisplayID) {
        switch result {
        case .failure(let error):
            toast.hide()
            ErrorAlert.show(L("Teks gagal dibaca"), error.localizedDescription)
        case .success(""): toast.show(L("Tidak ada teks"), detail: L("Clipboard tidak diubah."), symbol: "text.viewfinder", on: display)
        case .success(let text):
            guard TextRecognizer.copy(text) else { toast.hide(); ErrorAlert.show(L("Teks gagal disalin"), L("Clipboard menolak teksnya. Coba lagi.")); return }
            toast.show(L("Teks disalin"), detail: TextLayout.summary(text), symbol: "checkmark.circle.fill", on: display)
        }
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if scroller.isActive {
            add(L("Selesaikan Scroll"), #selector(captureScroll), to: menu, combo: model.hotKeys[.scroll])
            add(L("Batalkan Scroll"), #selector(cancelScroll), to: menu)
            return
        }
        add(L("Ambil Area"), #selector(captureArea), to: menu, combo: model.hotKeys[.area])
        add(L("Ambil Window"), #selector(captureWindow), to: menu)
        add(L("Ambil Layar Penuh"), #selector(captureFull), to: menu, combo: model.hotKeys[.fullScreen])
        if !recorder.isActive { add(L("Ambil Scroll"), #selector(captureScroll), to: menu, combo: model.hotKeys[.scroll]) }
        add(L("Ambil Teks"), #selector(captureText), to: menu, combo: model.hotKeys[.text])
        menu.addItem(.separator())
        if recorder.isActive {
            if recorder.canTogglePause { add(recorder.isPaused ? L("Lanjutkan Rekaman") : L("Jeda Rekaman"), #selector(togglePause), to: menu) }
            add(L("Hentikan Rekaman"), #selector(stopRecording), to: menu, combo: model.hotKeys[.toolbar])
        } else {
            add(L("Rekam Area"), #selector(recordArea), to: menu)
            add(L("Rekam Window"), #selector(recordWindow), to: menu)
            add(L("Rekam Layar Penuh"), #selector(recordFull), to: menu)
            menu.addItem(.separator())
            add(L("Toolbar Capture"), #selector(captureToolbar), to: menu, combo: model.hotKeys[.toolbar])
        }
        if !store.shots.isEmpty || store.lastSaved != nil { menu.addItem(.separator()) }
        if !store.shots.isEmpty, !recorder.isActive { add(L("Buka Panel Hasil"), #selector(openPanel), to: menu) }
        if store.lastSaved != nil {
            add(L("Tampilkan Hasil Terakhir di Finder"), #selector(revealLast), to: menu)
        }
        menu.addItem(.separator())
        add(L("Buka Folder Screenshot"), #selector(openShotFolder), to: menu)
        add(L("Buka Folder Rekaman"), #selector(openVideoFolder), to: menu)
        add(L("Buka Folder Scroll"), #selector(openScrollFolder), to: menu)
        menu.addItem(.separator())
        add("Settings…", #selector(openSettings), to: menu, combo: KeyCombo(keyCode: 43, modifiers: .command, key: ","))
        let quit = menu.addItem(withTitle: "Quit SnapCraft", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
    }

    private func add(_ title: String, _ action: Selector, to menu: NSMenu, combo: KeyCombo? = nil) {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        guard let combo, combo.key.count == 1 else { return }
        item.keyEquivalent = combo.key.lowercased()
        var flags: NSEvent.ModifierFlags = []
        if combo.modifiers.contains(.command) { flags.insert(.command) }
        if combo.modifiers.contains(.shift) { flags.insert(.shift) }
        if combo.modifiers.contains(.option) { flags.insert(.option) }
        if combo.modifiers.contains(.control) { flags.insert(.control) }
        item.keyEquivalentModifierMask = flags
    }

    /// Tidak terlihat karena app tanpa ikon Dock, tetapi membuat pintasan ⌘ bekerja di Settings dan editor.
    private func makeMainMenu() -> NSMenu {
        let submenu = NSMenu()
        submenu.addItem(withTitle: L("Simpan"), action: #selector(EditorCanvasView.saveDocument(_:)), keyEquivalent: "s")
        submenu.addItem(withTitle: "Tutup", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        submenu.addItem(withTitle: "Quit SnapCraft", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let main = NSMenu(), item = NSMenuItem()
        item.submenu = submenu
        main.addItem(item)

        let edit = NSMenu(), editItem = NSMenuItem()
        edit.addItem(withTitle: L("Urungkan"), action: #selector(EditorCanvasView.undo(_:)), keyEquivalent: "z")
        edit.addItem(withTitle: L("Ulangi"), action: #selector(EditorCanvasView.redo(_:)), keyEquivalent: "z").keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(withTitle: "Potong", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L("Salin"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L("Tempel"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: L("Pilih Semua"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        return main
    }

    @objc private func captureArea() { perform(.area) }
    @objc private func captureWindow() { capture.select(.window, showsToolbar: false) }
    @objc private func captureFull() { perform(.fullScreen) }
    @objc private func captureText() { perform(.text) }
    @objc private func captureScroll() { perform(.scroll) }
    @objc private func cancelScroll() { scroller.cancel() }
    @objc private func captureToolbar() { perform(.toolbar) }
    @objc private func recordArea() { capture.select(.area, showsToolbar: false, purpose: .recording) }
    @objc private func recordWindow() { capture.select(.window, showsToolbar: false, purpose: .recording) }
    @objc private func recordFull() { capture.select(.fullScreen, showsToolbar: false, purpose: .recording) }
    @objc private func stopRecording() { recorder.stop() }
    @objc private func togglePause() { recorder.togglePause() }

    /// Selama merekam: klik kiri = berhenti, klik kanan = menu.
    @objc private func statusClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            if recorder.isActive { statusItem.menu = nil }
        } else {
            recorder.stop()
        }
    }

    private func updateStatusItem() {
        guard let button = statusItem.button else { return }
        clock?.invalidate()
        clock = nil
        guard recorder.isActive else {
            statusItem.menu = menu
            statusItem.length = NSStatusItem.squareLength
            button.image = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "SnapCraft")
            button.imagePosition = .imageOnly
            button.title = ""
            button.toolTip = nil
            return
        }
        statusItem.menu = nil
        statusItem.length = NSStatusItem.variableLength
        button.target = self
        button.action = #selector(statusClicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.image = NSImage(systemSymbolName: recorder.isPaused ? "pause.circle.fill" : "stop.circle.fill", accessibilityDescription: L("Hentikan rekaman"))
        button.imagePosition = .imageLeading
        button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        button.toolTip = L("Klik untuk berhenti merekam")
        tick()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
    }

    private func tick() {
        let title = " " + Clock.text(recorder.elapsed)
        if statusItem.button?.title != title { statusItem.button?.title = title }
    }

    @objc private func openSettings() { showSettings() }
    @objc private func revealLast() {
        guard let url = store.lastSaved else { return }
        store.reveal(url)
    }
    @objc private func openShotFolder() { store.openFolder(.image) }
    @objc private func openVideoFolder() { store.openFolder(.video) }
    @objc private func openScrollFolder() { store.openFolder(.scroll) }
    @objc private func openPanel() { panel.openForKeyboard() }

    // MARK: Tampilan

    private func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model, store: store, preferences: preferences, recording: recordingPreferences, language: language)))
            window.title = "Settings SnapCraft"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            settingsWindow = window
        }
        model.refresh()
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// Dilepas supaya pengecekan berkala di Settings ikut berhenti.
    func windowWillClose(_ notification: Notification) { settingsWindow = nil }
}
