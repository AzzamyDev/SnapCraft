import Foundation
import SnapCore

@MainActor @Observable
final class LanguagePreference {
    var choice: AppLanguage {
        didSet {
            defaults.set(choice.rawValue, forKey: Self.key)
            Self.apply(choice, defaults)
        }
    }
    @ObservationIgnored private let defaults: UserDefaults
    private nonisolated static let key = "language"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        choice = Self.saved(defaults)
    }

    private nonisolated static func saved(_ defaults: UserDefaults) -> AppLanguage {
        defaults.string(forKey: key).flatMap(AppLanguage.init) ?? .system
    }

    /// Dipanggil paling awal, juga di proses bantu OCR.
    nonisolated static func applySaved(_ defaults: UserDefaults = .standard) { apply(saved(defaults), defaults) }

    private nonisolated static func apply(_ choice: AppLanguage, _ defaults: UserDefaults) {
        // Dibaca dari pengaturan macOS, bukan Locale, karena yang itu bisa terpengaruh pilihan app ini.
        let system = defaults.persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String]
        Localization.shared.use(choice, preferred: system ?? Locale.preferredLanguages)
    }
}
