import AppKit
import SwiftUI

/// Panel kita tidak mengaktifkan app, dan macOS mengabaikan kursor dari app yang tidak aktif.
/// Izinnya hanya ada lewat properti window server yang tidak didokumentasikan; jika hilang
/// di macOS baru, kursornya tetap panah dan yang lain tidak terpengaruh.
enum BackgroundCursor {
    static func allow() {
        typealias Connection = @convention(c) () -> Int32
        typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        let handle = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let connection = dlsym(handle, "_CGSDefaultConnection"), let set = dlsym(handle, "CGSSetConnectionProperty") else { return }
        let id = unsafeBitCast(connection, to: Connection.self)()
        _ = unsafeBitCast(set, to: SetProperty.self)(id, id, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }
}

extension View {
    /// Kursor tangan di atas tombol yang bisa diklik.
    func pointerCursor() -> some View { modifier(PointerCursor()) }
}

private struct PointerCursor: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled
    func body(content: Content) -> some View { content.background(CursorArea(isEnabled: isEnabled)) }
}

private struct CursorArea: NSViewRepresentable {
    let isEnabled: Bool
    func makeNSView(context: Context) -> CursorView { CursorView() }
    func updateNSView(_ view: CursorView, context: Context) { view.isEnabled = isEnabled }
}

/// Tracking area tetap bekerja saat window bukan key, dan view ini tidak mengambil klik.
private final class CursorView: NSView {
    var isEnabled = true
    private var isInside = false

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeAlways, .inVisibleRect], owner: self))
    }

    private func apply() {
        isInside = true
        (isEnabled ? NSCursor.pointingHand : .arrow).set()
    }

    override func mouseEntered(with event: NSEvent) { apply() }
    override func mouseMoved(with event: NSEvent) { apply() }
    override func cursorUpdate(with event: NSEvent) { apply() }
    override func mouseExited(with event: NSEvent) { leave() }

    /// Tombol bisa hilang saat masih di bawah kursor, misalnya setelah panel ditutup.
    override func viewWillMove(toWindow window: NSWindow?) {
        if window == nil { leave() }
        super.viewWillMove(toWindow: window)
    }

    private func leave() {
        guard isInside else { return }
        isInside = false
        NSCursor.arrow.set()
    }
}

final class PointerButton: NSButton {
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .cursorUpdate, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { NSCursor.pointingHand.set() }
    override func cursorUpdate(with event: NSEvent) { NSCursor.pointingHand.set() }
    override func mouseExited(with event: NSEvent) { NSCursor.arrow.set() }
}
