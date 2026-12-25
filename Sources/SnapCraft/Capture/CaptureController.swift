import AppKit
import ScreenCaptureKit
import SnapCore

@MainActor
final class CaptureController {
    private let store: ShotStore
    private var overlay: SelectionOverlay?
    private var sourceApp = ""
    var onNeedsPermission: () -> Void = {}
    var onRecord: (Selection, String, CGDirectDisplayID) -> Void = { _, _, _ in }
    var onScroll: (Selection, String, CGDirectDisplayID) -> Void = { _, _, _ in }
    /// OCR belum selesai setelah sesaat, misalnya untuk layar penuh.
    var onSlowText: (CGDirectDisplayID) -> Void = { _ in }
    var onText: (Result<String, Error>, CGDirectDisplayID) -> Void = { _, _ in }
    var onStored: (UUID, CGDirectDisplayID) -> Void = { _, _ in }

    init(store: ShotStore) {
        self.store = store
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    @objc private func screensChanged() { overlay?.finish(nil) }

    func select(_ mode: CaptureMode, showsToolbar: Bool, purpose: CapturePurpose = .screenshot) {
        guard prepare() else { return }
        let overlay = SelectionOverlay(mode: mode, showsToolbar: showsToolbar, purpose: purpose) { [weak self] selection in
            self?.overlay = nil
            if let selection { self?.capture(selection) }
        }
        self.overlay = overlay
        overlay.show()
    }

    func captureFullScreen() {
        guard prepare(), let screen = NSScreen.underMouse else { return }
        capture(Selection(target: .display(screen.displayID, rect: nil), mode: .fullScreen, app: nil))
    }

    private func prepare() -> Bool {
        overlay?.finish(nil)
        guard ScreenPermission.isGranted else { onNeedsPermission(); return false }
        sourceApp = NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
        return true
    }

    private func capture(_ selection: Selection) {
        let app = selection.app ?? sourceApp, date = Date()
        let display: CGDirectDisplayID
        if case .display(let id, _) = selection.target { display = id } else { display = NSScreen.underMouse?.displayID ?? CGMainDisplayID() }
        if selection.purpose == .recording { onRecord(selection, app, display); return }
        if selection.purpose == .scroll { onScroll(selection, app, display); return }
        Task {
            do {
                let image = try await ScreenCapturer.capture(selection.target)
                ShutterSound.play()
                if selection.purpose == .text {
                    let slow = Task {
                        try await Task.sleep(for: .seconds(0.6))
                        onSlowText(display)
                    }
                    let text: Result<String, Error>
                    do { text = .success(try await TextRecognizer.recognize(image.png)) } catch { text = .failure(error) }
                    slow.cancel()
                    onText(text, display)
                    return
                }
                if let id = store.store(image, label: selection.mode.label, app: app, date: date) { onStored(id, display) }
            } catch let error as SCStreamError where error.code == .userDeclined {
                onNeedsPermission()
            } catch {
                ErrorAlert.show(selection.purpose == .text ? L("Teks gagal diambil") : L("Screenshot gagal"), error.localizedDescription)
            }
        }
    }
}
