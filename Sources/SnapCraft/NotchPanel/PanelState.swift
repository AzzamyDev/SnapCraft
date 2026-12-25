import Foundation
import SnapCore

@MainActor @Observable
final class PanelPreferences {
    var retention: PanelRetention { didSet { defaults.set(retention.rawValue, forKey: "panelRetention") } }
    /// Ringkas dulu, terbuka saat kursor diarahkan ke notch.
    var compactFirst: Bool { didSet { defaults.set(compactFirst, forKey: "panelCompactFirst") } }
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        retention = defaults.string(forKey: "panelRetention").flatMap(PanelRetention.init) ?? .forever
        compactFirst = defaults.bool(forKey: "panelCompactFirst")
    }
}

@MainActor @Observable
final class PanelState {
    var isOpen = false
    var selected: UUID?
    var isConfirmingDelete = false
    /// Tanda singkat di tombol Salin.
    var justCopied = false
    /// Tanda singkat di tombol Teks.
    var justCopiedText = false
    var isReadingText = false
    var layout: NotchLayout

    init(layout: NotchLayout) { self.layout = layout }
}
