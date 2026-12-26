import AppKit
import SnapCore
import SwiftUI

struct Selection {
    let target: CaptureTarget
    let mode: CaptureMode
    /// Pemilik window; nil untuk area dan layar penuh.
    let app: String?
    var purpose = CapturePurpose.screenshot
}

/// Satu panel transparan per layar. App yang aktif tidak kehilangan fokus.
@MainActor
final class SelectionOverlay {
    let state: OverlayState
    private(set) var hovered: WindowInfo?
    private(set) var activeDisplay: CGDirectDisplayID
    private var windows: [WindowInfo] = []
    private var panels: [OverlayPanel] = []
    private let onFinish: (Selection?) -> Void

    init(mode: CaptureMode, showsToolbar: Bool, purpose: CapturePurpose = .screenshot, onFinish: @escaping (Selection?) -> Void) {
        state = OverlayState(mode: mode, showsToolbar: showsToolbar, purpose: purpose)
        activeDisplay = NSScreen.underMouse?.displayID ?? CGMainDisplayID()
        self.onFinish = onFinish
    }

    func show() {
        windows = WindowList.current()
        for screen in NSScreen.screens {
            let panel = OverlayPanel(screen: screen)
            let view = OverlayView(frame: CGRect(origin: .zero, size: screen.frame.size), overlay: self,
                                   displayID: screen.displayID, scale: screen.backingScaleFactor)
            if screen.displayID == activeDisplay { view.addToolbar(bottomInset: screen.visibleFrame.minY - screen.frame.minY) }
            panel.contentView = view
            panel.onKey = { [weak self] in self?.handleKey($0) ?? false }
            panel.orderFrontRegardless()
            // Harus sama dengan panel notch, supaya overlay tetap di atasnya.
            NotchSpace.join(panel)
            panels.append(panel)
        }
        let active = panels.first { ($0.contentView as? OverlayView)?.displayID == activeDisplay } ?? panels.first
        active?.makeKey()
        updateHoverFromMouse()
    }

    func close() {
        panels.forEach { $0.orderOut(nil); $0.contentView = nil }
        panels = []
        NSCursor.arrow.set()
    }

    func finish(_ selection: Selection?) {
        guard !panels.isEmpty else { return }
        close()
        var result = selection
        result?.purpose = state.purpose
        onFinish(result)
    }

    func setMode(_ mode: CaptureMode) {
        guard !state.isDragging else { return }
        state.mode = mode
        if mode == .window { windows = WindowList.current() }
        updateHoverFromMouse()
        redraw()
    }

    func toggle(_ purpose: CapturePurpose) { state.purpose = state.purpose == purpose ? .screenshot : purpose }

    func hover(display: CGDirectDisplayID, global: CGPoint?) {
        let window = state.mode == .window ? global.flatMap { WindowPicker.topmost(at: $0, in: windows) } : nil
        guard window != hovered || display != activeDisplay else { return }
        hovered = window
        activeDisplay = display
        redraw()
    }

    func captureHovered() {
        guard let hovered else { return }
        finish(Selection(target: .window(hovered.id), mode: .window, app: hovered.app))
    }

    func captureActiveDisplay() {
        finish(Selection(target: .display(activeDisplay, rect: nil), mode: .fullScreen, app: nil))
    }

    private func updateHoverFromMouse() {
        guard let point = CGEvent(source: nil)?.location, let screen = NSScreen.underMouse else { return }
        hover(display: screen.displayID, global: point)
    }

    private func redraw() { panels.forEach { $0.contentView?.needsDisplay = true } }

    private func handleKey(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 53: finish(nil)
        case 49: setMode(state.mode == .window ? .area : .window)
        case 48 where state.showsToolbar: setMode(state.mode.next)
        case 1 where state.showsToolbar: toggle(.scroll)
        case 15 where state.showsToolbar: toggle(.recording)
        case 17 where state.showsToolbar: toggle(.text)
        case 36, 76:
            if state.mode == .window { captureHovered() }
            if state.mode == .fullScreen { captureActiveDisplay() }
        default: return false
        }
        return true
    }
}

final class OverlayPanel: NSPanel {
    var onKey: ((NSEvent) -> Bool)?

    init(screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        acceptsMouseMovedEvents = true
        // Tanpa ini klik di bagian yang sepenuhnya transparan tembus ke app di bawahnya.
        ignoresMouseEvents = false
        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { true }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, onKey?(event) == true { return }
        super.sendEvent(event)
    }
}

private final class ToolbarHost: NSHostingView<CaptureToolbar> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class OverlayView: NSView {
    let displayID: CGDirectDisplayID
    private weak var overlay: SelectionOverlay?
    private let scale: CGFloat
    private var toolbar: NSView?
    private var dragStart: CGPoint?
    private var selection = CGRect.zero

    init(frame: CGRect, overlay: SelectionOverlay, displayID: CGDirectDisplayID, scale: CGFloat) {
        self.overlay = overlay
        self.displayID = displayID
        self.scale = scale
        super.init(frame: frame)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .cursorUpdate, .activeAlways, .inVisibleRect], owner: self))
        setAccessibilityLabel(L("Pilih bagian layar"))
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    /// Kiri atas = (0,0), sama dengan ScreenCaptureKit.
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func addToolbar(bottomInset: CGFloat) {
        guard let overlay else { return }
        let host = ToolbarHost(rootView: CaptureToolbar(state: overlay.state, select: { [weak overlay] in overlay?.setMode($0) },
                                                        toggle: { [weak overlay] in overlay?.toggle($0) }))
        let size = host.fittingSize
        host.frame = CGRect(x: ((bounds.width - size.width) / 2).rounded(), y: bounds.height - bottomInset - size.height - 32,
                            width: size.width, height: size.height)
        addSubview(host)
        toolbar = host
    }

    private func point(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }
    private func overToolbar(_ p: CGPoint) -> Bool { overlay?.state.showsToolbar == true && toolbar?.frame.contains(p) == true }

    private func hover(_ event: NSEvent) {
        let p = point(event), origin = CGDisplayBounds(displayID).origin
        let blocked = overToolbar(p)
        overlay?.hover(display: displayID, global: blocked ? nil : CGPoint(x: p.x + origin.x, y: p.y + origin.y))
        (blocked ? NSCursor.pointingHand : overlay?.state.mode == .area ? .crosshair : .pointingHand).set()
    }

    override func mouseMoved(with event: NSEvent) { hover(event) }
    override func mouseEntered(with event: NSEvent) { hover(event) }
    override func cursorUpdate(with event: NSEvent) { hover(event) }

    override func mouseDown(with event: NSEvent) {
        let p = point(event)
        guard let overlay, overlay.state.mode == .area, !overToolbar(p) else { return }
        dragStart = p
        selection = .zero
        overlay.state.isDragging = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragStart else { return }
        selection = Geometry.pixelAligned(Geometry.selection(from: dragStart, to: point(event), in: bounds), scale: scale)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let overlay else { return }
        let p = point(event)
        if dragStart != nil {
            dragStart = nil
            overlay.state.isDragging = false
            // Klik tanpa seret bukan seleksi.
            guard selection.width >= 3, selection.height >= 3 else { selection = .zero; needsDisplay = true; return }
            overlay.finish(Selection(target: .display(displayID, rect: selection), mode: .area, app: nil))
        } else if !overToolbar(p) {
            hover(event)
            if overlay.state.mode == .window { overlay.captureHovered() }
            if overlay.state.mode == .fullScreen { overlay.captureActiveDisplay() }
        }
    }

    // MARK: Gambar

    private var highlight: CGRect? {
        guard let overlay else { return nil }
        switch overlay.state.mode {
        case .area: return selection.isEmpty ? nil : selection
        case .window: return overlay.hovered.map { Geometry.local($0.frame, display: CGDisplayBounds(displayID)) }
        case .fullScreen: return overlay.activeDisplay == displayID ? bounds : nil
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let hole = highlight
        let dim = NSBezierPath(rect: bounds)
        if let hole { dim.append(NSBezierPath(rect: hole)); dim.windingRule = .evenOdd }
        NSColor.black.withAlphaComponent(0.4).setFill()
        dim.fill()
        guard let hole, hole.intersects(bounds) else { return }

        Theme.accent.setStroke()
        let isFull = overlay?.state.mode == .fullScreen
        let border = NSBezierPath(rect: isFull ? hole.insetBy(dx: 2, dy: 2) : hole.insetBy(dx: -1, dy: -1))
        border.lineWidth = isFull ? 4 : 2
        border.stroke()
        if overlay?.state.mode == .area {
            Theme.accent.setFill()
            for x in [hole.minX, hole.maxX] {
                for y in [hole.minY, hole.maxY] { NSBezierPath(ovalIn: CGRect(x: x - 4, y: y - 4, width: 8, height: 8)).fill() }
            }
        }
        drawSize(of: hole)
    }

    private func drawSize(of rect: CGRect) {
        let px = Geometry.pixelSize(rect.size, scale: scale)
        let text = NSAttributedString(string: "\(px.width) × \(px.height)", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold), .foregroundColor: NSColor.white
        ])
        let size = CGSize(width: ceil(text.size().width) + 14, height: ceil(text.size().height) + 7)
        // Di bawah kanan seleksi; masuk ke dalam jika tidak muat.
        let visible = rect.intersection(bounds)
        var origin = CGPoint(x: visible.maxX - size.width, y: visible.maxY + 10)
        if origin.y + size.height > bounds.maxY { origin.y = visible.maxY - size.height - 10; origin.x -= 10 }
        origin.x = max(4, min(origin.x, bounds.maxX - size.width - 4))
        let box = CGRect(origin: origin, size: size)
        NSColor.black.setFill()
        NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6).fill()
        text.draw(at: CGPoint(x: box.minX + 7, y: box.minY + 3.5))
    }
}
