import AppKit
import SnapCore

/// Menghubungkan color picker sistem ke editor yang sedang dipakai.
@MainActor
final class CustomColor: NSObject {
    static let shared = CustomColor()
    private weak var model: EditorModel?
    private static let key = "editorCustomColor"

    /// Warna custom terakhir, diingat antar sesi.
    static var last: InkColor? {
        get {
            guard let c = UserDefaults.standard.array(forKey: key) as? [Double], c.count == 3 else { return nil }
            return InkColor(c[0], c[1], c[2])
        }
        set { UserDefaults.standard.set(newValue.map { [Double($0.red), Double($0.green), Double($0.blue)] }, forKey: key) }
    }

    func open(for model: EditorModel) {
        let panel = NSColorPanel.shared
        // Mengisi warna awal juga memicu action, jadi target dilepas dulu.
        panel.setTarget(nil)
        panel.setAction(nil)
        panel.showsAlpha = false
        panel.isContinuous = true
        panel.color = NSColor(cgColor: model.color.cg()) ?? .red
        self.model = model
        panel.setTarget(self)
        panel.setAction(#selector(changed(_:)))
        panel.makeKeyAndOrderFront(nil)
    }

    func close(for model: EditorModel) {
        guard self.model === model else { return }
        self.model = nil
        guard NSColorPanel.sharedColorPanelExists else { return }
        NSColorPanel.shared.setTarget(nil)
        NSColorPanel.shared.setAction(nil)
        NSColorPanel.shared.orderOut(nil)
    }

    @objc func changed(_ panel: NSColorPanel) {
        guard let c = panel.color.usingColorSpace(.sRGB) else { return }
        // Layar P3 bisa memberi nilai di luar sRGB.
        func clamp(_ v: CGFloat) -> CGFloat { min(max(0, v), 1) }
        model?.pickCustom(InkColor(clamp(c.redComponent), clamp(c.greenComponent), clamp(c.blueComponent)))
    }
}
