import Foundation

/// Nilai bit sama dengan modifier Carbon, jadi bisa langsung dipakai RegisterEventHotKey.
public struct KeyModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let command = KeyModifiers(rawValue: 1 << 8)
    public static let shift = KeyModifiers(rawValue: 1 << 9)
    public static let option = KeyModifiers(rawValue: 1 << 11)
    public static let control = KeyModifiers(rawValue: 1 << 12)
}

public struct KeyCombo: Codable, Hashable, Sendable {
    public let keyCode: UInt32
    public let modifiers: KeyModifiers
    /// Nama tombol untuk ditampilkan, sesuai layout keyboard saat direkam.
    public let key: String

    public init(keyCode: UInt32, modifiers: KeyModifiers, key: String) {
        self.keyCode = keyCode; self.modifiers = modifiers; self.key = key
    }

    public var display: String {
        let symbols: [(KeyModifiers, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        return symbols.filter { modifiers.contains($0.0) }.map(\.1).joined() + L(stored: key)
    }

    /// Tombol biasa tanpa ⌘, ⌥, atau ⌃ akan mengganggu pengetikan.
    public var isValid: Bool {
        let isFunctionKey = key.hasPrefix("F") && Int(key.dropFirst()) != nil
        return isFunctionKey || !modifiers.isDisjoint(with: [.command, .option, .control])
    }

    func sameKeys(_ other: KeyCombo) -> Bool { keyCode == other.keyCode && modifiers == other.modifiers }
}

public enum HotKeyAction: String, CaseIterable, Codable, Sendable {
    case fullScreen, area, toolbar, text, scroll

    /// Yang default-nya memakai pintasan screenshot bawaan macOS.
    static let builtIn: [HotKeyAction] = [.fullScreen, .area, .toolbar]

    public var title: String {
        switch self {
        case .fullScreen: return L("Layar penuh")
        case .area: return L("Area atau window")
        case .toolbar: return L("Toolbar dan rekam")
        case .text: return L("Ambil teks")
        case .scroll: return "Scrolling capture"
        }
    }

    /// ⇧⌘3 sampai ⇧⌘5 sama dengan pintasan screenshot bawaan macOS.
    public var defaultCombo: KeyCombo {
        switch self {
        case .fullScreen: return KeyCombo(keyCode: 20, modifiers: [.shift, .command], key: "3")
        case .area: return KeyCombo(keyCode: 21, modifiers: [.shift, .command], key: "4")
        case .toolbar: return KeyCombo(keyCode: 23, modifiers: [.shift, .command], key: "5")
        case .text: return KeyCombo(keyCode: 22, modifiers: [.shift, .command], key: "6")
        case .scroll: return KeyCombo(keyCode: 26, modifiers: [.shift, .command], key: "7")
        }
    }
}

public enum HotKeyError: LocalizedError, Equatable {
    case needsModifier
    case usedBy(HotKeyAction)
    public var errorDescription: String? {
        switch self {
        case .needsModifier: return L("Pintasan harus memakai ⌘, ⌥, atau ⌃.")
        case .usedBy(let action): return L("Sudah dipakai untuk \(action.title).")
        }
    }
}

public struct HotKeySettings: Codable, Equatable, Sendable {
    /// Hanya yang diubah user. Kunci berupa String supaya aksi yang tidak dikenal tidak merusak pembacaan.
    private var custom: [String: KeyCombo] = [:]

    public init() {}

    public subscript(action: HotKeyAction) -> KeyCombo { custom[action.rawValue] ?? action.defaultCombo }

    public mutating func assign(_ combo: KeyCombo, to action: HotKeyAction) throws {
        guard combo.isValid else { throw HotKeyError.needsModifier }
        if let other = HotKeyAction.allCases.first(where: { $0 != action && self[$0].sameKeys(combo) }) {
            throw HotKeyError.usedBy(other)
        }
        custom[action.rawValue] = combo.sameKeys(action.defaultCombo) ? nil : combo
    }

    /// True jika ada pintasan app yang sama dengan pintasan screenshot bawaan.
    public var overlapsBuiltIn: Bool {
        HotKeyAction.allCases.contains { mine in
            HotKeyAction.builtIn.contains { self[mine].sameKeys($0.defaultCombo) }
        }
    }

    public static func == (a: Self, b: Self) -> Bool { HotKeyAction.allCases.allSatisfy { a[$0] == b[$0] } }
}
