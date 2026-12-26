import AppKit
import SnapCore
import SwiftUI

/// Kontrol selama merekam, menempel di notch. Milik app ini, jadi tidak ikut terekam.
struct RecordingBar: View {
    let recorder: RecordingController
    let layout: NotchLayout

    private var shape: AnyShape {
        layout.hasNotch
            ? AnyShape(UnevenRoundedRectangle(bottomLeadingRadius: 12, bottomTrailingRadius: 12, style: .continuous))
            : AnyShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    var body: some View {
        HStack(spacing: 6) {
            status
            Spacer(minLength: layout.notchWidth)
            button(isPaused ? "play.fill" : "pause.fill", isPaused ? L("Lanjut") : L("Jeda"), fill: .white.opacity(0.18)) { recorder.togglePause() }
                .disabled(!recorder.canTogglePause)
                .opacity(recorder.canTogglePause ? 1 : 0.4)
            button("stop.fill", L("Berhenti"), fill: Color(nsColor: Theme.recording)) { recorder.stop() }
                .disabled(isStopping)
                .opacity(isStopping ? 0.4 : 1)
        }
        .padding(.leading, 14).padding(.trailing, layout.hasNotch ? 12 : 7)
        .frame(width: layout.recordingFrame.width, height: layout.recordingFrame.height)
        .background(.black, in: shape)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    private var isPaused: Bool { if case .paused = recorder.state { return true } else { return false } }
    private var isStopping: Bool { if case .stopping = recorder.state { return true } else { return false } }

    private var status: some View {
        HStack(spacing: 7) {
            Circle().fill(Color(nsColor: isPaused ? Theme.accent : Theme.recording)).frame(width: 8, height: 8)
            TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                Text(Clock.text(recorder.elapsed)).font(.system(size: 13, weight: .semibold).monospacedDigit())
            }
            if !layout.hasNotch { Text(caption).font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)) }
        }
        .fixedSize()
        .help(caption)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(caption), \(Clock.text(recorder.elapsed))")
    }

    private var caption: String {
        switch recorder.state {
        case .idle, .stopping: return L("Menyimpan")
        case .starting: return L("Menyiapkan")
        case .recording: return L("Merekam")
        case .pausing, .paused: return L("Dijeda")
        }
    }

    private func button(_ symbol: String, _ title: String, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                // Di samping notch hanya muat ikon.
                if !layout.hasNotch { Text(title).font(.system(size: 12, weight: .medium)) }
            }
            .padding(.horizontal, layout.hasNotch ? 0 : 9)
            .frame(minWidth: 32)
            .frame(height: layout.hasNotch ? 26 : 30)
            .background(fill, in: RoundedRectangle(cornerRadius: layout.hasNotch ? 8 : 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).pointerCursor()
        .fixedSize()
        .help(title)
        .accessibilityLabel(title)
    }
}

/// Klik pertama langsung mengenai tombol walau app lain yang aktif.
private final class BarHostingView<Content: View>: NSHostingView<Content> {
    override var needsPanelToBecomeKey: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Panel kontrol di notch yang tidak mengambil fokus dari app yang sedang diambil.
final class NotchBarPanel: NSPanel {
    init(_ content: some View, frame: CGRect, title: String) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        self.title = title
        becomesKeyOnlyIfNeeded = true
        styleAsNotchOverlay()
        let host = BarHostingView(rootView: content)
        // Area notch dihitung sendiri.
        host.safeAreaRegions = []
        host.sizingOptions = []
        contentView = host
        setFrame(frame, display: false)
    }

    /// macOS biasanya menggeser window yang menutupi menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

extension NSPanel {
    func styleAsNotchOverlay() {
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    /// Bingkai penanda di sekeliling area yang diambil. Klik dan scroll tembus.
    static func areaFrame(_ rect: CGRect, display: CGDirectDisplayID, color: NSColor) -> NSPanel? {
        guard let screen = NSScreen.screens.first(where: { $0.displayID == display }) else { return nil }
        let area = CGRect(x: screen.frame.minX + rect.minX, y: screen.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
        let panel = NSPanel(contentRect: area.insetBy(dx: -3, dy: -3), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.styleAsNotchOverlay()
        panel.ignoresMouseEvents = true
        let view = NSView()
        view.wantsLayer = true
        view.layer?.borderWidth = 2
        view.layer?.borderColor = color.cgColor
        panel.contentView = view
        panel.orderFrontRegardless()
        return panel
    }
}
