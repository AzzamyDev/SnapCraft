import AppKit
import SnapCore
import SwiftUI

/// Pemberitahuan singkat di notch, karena teks OCR tidak masuk panel hasil.
@MainActor
final class NotchToast {
    private(set) var isVisible = false { didSet { if isVisible != oldValue { onVisibleChange() } } }
    var onVisibleChange: () -> Void = {}
    /// Selama merekam, kontrol rekaman tetap di atas dan pemberitahuan muncul di bawahnya.
    var recordingBar: () -> NSWindow? = { nil }
    private var panel: NSPanel?
    private var hiding: Task<Void, Never>?

    /// `stays`: tampil sampai diganti atau ditutup, untuk pekerjaan yang masih berjalan.
    func show(_ title: String, detail: String, symbol: String, on display: CGDirectDisplayID, stays: Bool = false) {
        guard let screen = NSScreen.screens.first(where: { $0.displayID == display }) ?? NSScreen.main else { return }
        hiding?.cancel()
        panel?.orderOut(nil)
        isVisible = true
        let layout = screen.notchLayout, bar = recordingBar()
        var frame = layout.toastFrame
        if !layout.hasNotch, let bar, bar.frame.intersects(frame) { frame.origin.y = bar.frame.minY - 6 - frame.height }
        let panel = ToastPanel(frame)
        let host = NSHostingView(rootView: ToastView(title: title, detail: detail, symbol: symbol, layout: layout))
        host.safeAreaRegions = []
        host.sizingOptions = []
        panel.contentView = host
        panel.setFrame(frame, display: false)
        panel.orderFrontRegardless()
        NotchSpace.join(panel)
        bar?.orderFrontRegardless()
        self.panel = panel
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: title, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        guard !stays else { return }
        hiding = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            if !Task.isCancelled { self?.hide() }
        }
    }

    func hide() {
        hiding?.cancel()
        panel?.orderOut(nil)
        panel = nil
        isVisible = false
    }
}

private final class ToastPanel: NSPanel {
    init(_ frame: CGRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = L("Pemberitahuan SnapCraft")
        styleAsNotchOverlay()
        ignoresMouseEvents = true
    }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private struct ToastView: View {
    let title: String
    let detail: String
    let symbol: String
    let layout: NotchLayout

    private var shape: AnyShape {
        layout.hasNotch
            ? AnyShape(UnevenRoundedRectangle(bottomLeadingRadius: 18, bottomTrailingRadius: 18, style: .continuous))
            : AnyShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(Color(nsColor: Theme.accent))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(verbatim: detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7))
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(height: NotchLayout.toastHeight)
        // Isi selalu di bawah area fisik notch.
        .frame(width: layout.toastFrame.width, height: layout.toastFrame.height, alignment: .bottom)
        .background(.black, in: shape)
        .foregroundStyle(.white)
    }
}
