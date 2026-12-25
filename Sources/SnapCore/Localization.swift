import Foundation
import Observation

public enum AppLanguage: String, CaseIterable, Sendable {
    case system, indonesian = "id", english = "en"

    /// `preferred` adalah daftar bahasa macOS, terurut.
    func resolved(preferred: [String]) -> AppLanguage {
        guard self == .system else { return self }
        // "in" adalah kode lama untuk bahasa Indonesia.
        return preferred.first.map { $0.hasPrefix("id") || $0.hasPrefix("in") } == true ? .indonesian : .english
    }
}

/// Bahasa tampilan. Tampilan SwiftUI yang memanggil `L` ikut digambar ulang saat bahasanya diganti.
public final class Localization: Observable, @unchecked Sendable {
    public static let shared = Localization()
    private let registrar = ObservationRegistrar()
    private let lock = NSLock()
    private var stored = AppLanguage.indonesian

    /// Bahasa yang sedang dipakai, tidak pernah `.system`.
    public var current: AppLanguage {
        registrar.access(self, keyPath: \.current)
        return lock.withLock { stored }
    }

    public func use(_ language: AppLanguage, preferred: [String]) {
        let next = language.resolved(preferred: preferred)
        guard next != lock.withLock({ stored }) else { return }
        registrar.withMutation(of: self, keyPath: \.current) { lock.withLock { stored = next } }
    }

    public var locale: Locale { Locale(identifier: current == .english ? "en_US" : "id_ID") }
}

/// Teks Indonesia sekaligus kunci terjemahan. Isi sisipan menjadi `%@` di kunci.
public struct LocalizedText: ExpressibleByStringInterpolation, Sendable {
    public struct StringInterpolation: StringInterpolationProtocol {
        var key = "", values: [String] = []
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { key += literal }
        public mutating func appendInterpolation<T>(_ value: T) { key += "%@"; values.append("\(value)") }
    }

    let key: String
    let values: [String]
    public init(stringLiteral value: String) { key = value; values = [] }
    public init(stringInterpolation: StringInterpolation) { key = stringInterpolation.key; values = stringInterpolation.values }

    func text(in language: AppLanguage) -> String {
        var format = key
        if language == .english { format = (values.first == "1" ? English.table[key + "#1"] : nil) ?? English.table[key] ?? key }
        // Dipotong dulu, supaya "%@" di dalam isi sisipan tidak ikut diganti.
        let parts = format.components(separatedBy: "%@")
        return zip(parts, values + [""]).map { $0 + $1 }.joined()
    }
}

public func L(_ text: LocalizedText) -> String { text.text(in: Localization.shared.current) }

/// Untuk teks yang disimpan dalam bahasa Indonesia, misalnya label hasil. Yang tidak dikenal ditampilkan apa adanya.
public func L(stored text: String) -> String {
    let suffix = " (edit)", isEdited = text.hasSuffix(suffix)
    let base = isEdited ? String(text.dropLast(suffix.count)) : text
    return LocalizedText(stringLiteral: base).text(in: Localization.shared.current) + (isEdited ? suffix : "")
}
