import AppKit
import ServiceManagement
import SnapCore

@MainActor @Observable
final class AppModel {
    private(set) var hotKeys: HotKeySettings
    private(set) var hotKeyErrors: [HotKeyAction: String] = [:]
    private(set) var hasPermission = ScreenPermission.isGranted
    private(set) var builtInActive = BuiltInShortcuts.stillEnabled
    private(set) var loginStatus = SMAppService.mainApp.status
    @ObservationIgnored private var center: HotKeyCenter!
    private static let key = "hotKeys"

    init(onHotKey: @escaping (HotKeyAction) -> Void) {
        hotKeys = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(HotKeySettings.self, from: $0) } ?? HotKeySettings()
        center = HotKeyCenter(onPress: onHotKey)
        registerHotKeys()
    }

    var showsBuiltInWarning: Bool { builtInActive && hotKeys.overlapsBuiltIn }

    func refresh() {
        // Hanya ditulis jika berubah supaya tampilan tidak digambar ulang terus.
        let permission = ScreenPermission.isGranted, builtIn = BuiltInShortcuts.stillEnabled, login = SMAppService.mainApp.status
        if permission != hasPermission { hasPermission = permission }
        if builtIn != builtInActive { builtInActive = builtIn }
        if login != loginStatus { loginStatus = login }
    }

    /// Hotkey dilepas selama perekaman supaya kombinasi lama tidak memicu capture.
    func recording(_ on: Bool) {
        if on { hotKeyErrors = [:]; center.unregister() } else { registerHotKeys() }
    }

    func assign(_ combo: KeyCombo, to action: HotKeyAction) {
        do {
            try hotKeys.assign(combo, to: action)
            save()
        } catch {
            hotKeyErrors[action] = error.localizedDescription
        }
    }

    func resetHotKeys() {
        hotKeys = HotKeySettings()
        save()
    }

    private func save() {
        do { UserDefaults.standard.set(try JSONEncoder().encode(hotKeys), forKey: Self.key) } catch {
            ErrorAlert.show(L("Pintasan tidak tersimpan"), error.localizedDescription)
        }
        registerHotKeys()
    }

    private func registerHotKeys() {
        hotKeyErrors = Dictionary(uniqueKeysWithValues: center.register(hotKeys).map { ($0, L("Pintasan ini tidak bisa didaftarkan. Pilih yang lain.")) })
    }

    func setOpenAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            ErrorAlert.show(L("Buka saat login gagal diubah"), error.localizedDescription)
        }
        refresh()
    }
}
