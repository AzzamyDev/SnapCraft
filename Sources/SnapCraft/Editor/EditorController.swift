import AppKit
import ImageIO
import SnapCore
import SwiftUI

/// Satu window editor per hasil.
@MainActor
final class EditorController: NSObject, NSWindowDelegate {
    private struct Session { let shot: Shot; let model: EditorModel; let window: NSWindow }
    private let store: ShotStore
    private var sessions: [Session] = []
    var onSaved: (UUID, CGDirectDisplayID) -> Void = { _, _ in }

    init(store: ShotStore) { self.store = store }

    func open(_ id: UUID) {
        if let open = sessions.first(where: { $0.shot.id == id }) { focus(open.window); return }
        guard let shot = store.shot(id), let (image, unit) = store.fullImage(id) else {
            ErrorAlert.show(L("Gambar tidak bisa dibuka"), L("File hasil ini rusak atau sudah hilang."))
            return
        }
        let model = EditorModel(base: image, unit: unit)
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Edit \(L(stored: shot.label))"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.delegate = self
        let actions = EditorActions(save: { [weak self, weak window] in if let window { self?.save(window) } },
                                    copy: { [weak self, weak window] in if let window { self?.copy(window) } })
        window.contentView = NSHostingView(rootView: EditorView(model: model, actions: actions))
        let room = (NSScreen.underMouse ?? NSScreen.main)?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
        let size = CGSize(width: min(max(980, CGFloat(image.width) / unit + 80), room.width * 0.9),
                          height: min(max(560, CGFloat(image.height) / unit + EditorView.topBarHeight + 156), room.height * 0.9))
        window.setFrame(CGRect(x: room.midX - size.width / 2, y: room.midY - size.height / 2, width: size.width, height: size.height), display: false)
        sessions.append(Session(shot: shot, model: model, window: window))
        focus(window)
    }

    private func focus(_ window: NSWindow) {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func session(_ window: NSWindow) -> Session? { sessions.first { $0.window === window } }

    private func copy(_ window: NSWindow) {
        guard let session = session(window) else { return }
        do {
            let image = try session.model.flattened()
            NSPasteboard.general.clearContents()
            guard NSPasteboard.general.setData(image.png, forType: .png) else { throw EditorError.renderFailed }
            session.model.flashCopied()
            NSAccessibility.post(element: window, notification: .announcementRequested,
                                 userInfo: [.announcement: L("Gambar tersalin"), .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        } catch {
            ErrorAlert.show(L("Gambar gagal disalin"), error.localizedDescription)
        }
    }

    /// Selalu jadi hasil baru; versi asli tidak ditimpa. Mengembalikan true jika berhasil.
    @discardableResult
    private func save(_ window: NSWindow) -> Bool {
        guard let session = session(window) else { return false }
        do {
            let image = try session.model.flattened(), base = session.shot.label
            let label = base.hasSuffix(" (edit)") ? base : base + " (edit)"
            guard let id = store.store(image, label: label, app: session.shot.app, date: Date(), alwaysSave: true) else { return false }
            if session.model.document.hidesData, store.notice == nil { store.notice = L("Tersimpan. Versi asli tanpa sensor masih ada di panel.") }
            session.model.markSaved()
            let display = window.screen?.displayID ?? CGMainDisplayID()
            window.close()
            onSaved(id, display)
            return true
        } catch {
            ErrorAlert.show(L("Gambar gagal disimpan"), error.localizedDescription)
            return false
        }
    }

    // MARK: Menutup

    /// Mengembalikan false jika user membatalkan.
    private func confirmClose(_ window: NSWindow) -> Bool {
        guard let session = session(window) else { return true }
        session.model.finishText()
        guard session.model.isDirty else { return true }
        focus(window)
        let alert = NSAlert()
        alert.messageText = L("Simpan perubahan?")
        alert.informativeText = L("Anotasi hilang jika tidak disimpan. Gambar aslinya tetap ada.")
        alert.addButton(withTitle: L("Simpan"))
        alert.addButton(withTitle: L("Batal"))
        alert.addButton(withTitle: L("Buang Perubahan")).hasDestructiveAction = true
        switch alert.runModal() {
        case .alertFirstButtonReturn: return save(window)
        case .alertThirdButtonReturn: return true
        default: return false
        }
    }

    func confirmQuit() -> Bool { sessions.map(\.window).allSatisfy { confirmClose($0) } }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        // save() sudah menutup window sendiri.
        confirmClose(sender) && session(sender) != nil
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        window.makeFirstResponder(nil)
        if let session = session(window) { CustomColor.shared.close(for: session.model) }
        sessions.removeAll { $0.window === window }
    }
}
