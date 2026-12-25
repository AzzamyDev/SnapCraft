import AppKit
import SnapCore
import SwiftUI

/// Tombol yang merekam pintasan baru. Esc membatalkan.
struct KeyRecorder: NSViewRepresentable {
    let title: String
    let combo: KeyCombo
    let onRecording: (Bool) -> Void
    let onRecord: (KeyCombo) -> Void

    func makeNSView(context: Context) -> KeyRecorderButton { KeyRecorderButton() }

    func updateNSView(_ view: KeyRecorderButton, context: Context) {
        view.onRecording = onRecording
        view.onRecord = onRecord
        view.combo = combo
        view.setAccessibilityLabel(L("Pintasan \(title), \(combo.display)"))
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: KeyRecorderButton, context: Context) -> CGSize? {
        CGSize(width: max(74, nsView.intrinsicContentSize.width + 28), height: 36)
    }
}

final class KeyRecorderButton: NSButton {
    var onRecording: (Bool) -> Void = { _ in }
    var onRecord: (KeyCombo) -> Void = { _ in }
    var combo: KeyCombo? { didSet { refresh() } }
    private var recording = false

    init() {
        super.init(frame: .zero)
        isBordered = false
        wantsLayer = true
        font = .systemFont(ofSize: 14, weight: .semibold)
        target = self
        action = #selector(toggle)
        refresh()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { true }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.cornerRadius = 9
        layer?.backgroundColor = (recording ? Theme.accent : NSColor.tertiarySystemFill).cgColor
    }

    private func refresh() {
        title = recording ? L("Tekan tombol…") : combo?.display ?? ""
        contentTintColor = recording ? Theme.onAccent : .labelColor
        invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    @objc private func toggle() {
        if recording { stop() } else if window?.makeFirstResponder(self) == true {
            recording = true
            onRecording(true)
            refresh()
        }
    }

    private func stop() {
        guard recording else { return }
        recording = false
        onRecording(false)
        refresh()
    }

    override func resignFirstResponder() -> Bool { stop(); return super.resignFirstResponder() }
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { stop() }
        super.viewWillMove(toWindow: newWindow)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard recording, event.type == .keyDown else { return super.performKeyEquivalent(with: event) }
        record(event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        if recording { record(event) } else { super.keyDown(with: event) }
    }

    private func record(_ event: NSEvent) {
        var mods: KeyModifiers = []
        if event.modifierFlags.contains(.command) { mods.insert(.command) }
        if event.modifierFlags.contains(.shift) { mods.insert(.shift) }
        if event.modifierFlags.contains(.option) { mods.insert(.option) }
        if event.modifierFlags.contains(.control) { mods.insert(.control) }
        if event.keyCode == 53, mods.isEmpty { stop(); return }
        let key = Self.names[event.keyCode] ?? event.characters(byApplyingModifiers: [])?.uppercased() ?? ""
        guard !key.isEmpty else { NSSound.beep(); return }
        stop()
        onRecord(KeyCombo(keyCode: UInt32(event.keyCode), modifiers: mods, key: key))
    }

    private static let names: [UInt16: String] = [
        49: "Spasi", 36: "↩", 76: "⌤", 48: "⇥", 51: "⌫", 117: "⌦", 53: "⎋", 123: "←", 124: "→", 125: "↓", 126: "↑",
        115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10",
        103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19"
    ]
}
