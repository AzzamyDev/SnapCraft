import ServiceManagement
import SnapCore
import SwiftUI

struct SettingsView: View {
    enum Page: String, CaseIterable { case general = "Umum", recording = "Rekaman", storage = "Penyimpanan" }
    let model: AppModel
    let store: ShotStore
    @Bindable var preferences: PanelPreferences
    let recording: RecordingPreferences
    @Bindable var language: LanguagePreference
    @State var page = Page.general

    /// Misalnya "0.2.0 (12)". Kosong jika dijalankan di luar bundle app.
    private static let version: String? = {
        let info = Bundle.main.infoDictionary
        guard let short = info?["CFBundleShortVersionString"] as? String, let build = info?["CFBundleVersion"] as? String else { return nil }
        return "\(short) (\(build))"
    }()

    var body: some View {
        VStack(spacing: 20) {
            Picker(L("Halaman"), selection: $page) {
                ForEach(Page.allCases, id: \.self) { Text(L(stored: $0.rawValue)).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 360)
            switch page {
            case .general: general
            case .recording: RecordingView(preferences: recording)
            case .storage: StorageView(store: store)
            }
        }
        .font(.system(size: 14))
        .padding(.horizontal, 40).padding(.top, 12).padding(.bottom, 32)
        .frame(width: 680)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var general: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("Gantikan screenshot bawaan macOS")).font(.system(size: 26, weight: .bold))
                Text(L("Matikan dulu pintasan bawaan supaya tombol yang biasa Anda pakai membuka SnapCraft."))
                    .foregroundStyle(.secondary)
            }
            if !model.hasPermission { permissionBanner }
            if model.showsBuiltInWarning {
                Banner(title: L("Pintasan bawaan masih aktif"),
                       text: L("Buka Keyboard, Keyboard Shortcuts, lalu Screenshots. Hilangkan semua centangnya.")) {
                    Button(L("Buka System Settings")) { SystemSettingsLink.openKeyboardShortcuts() }.buttonStyle(DarkButton())
                }
            }
            hotKeyList
            HStack {
                Text(L("Bahasa")).fontWeight(.medium)
                Spacer()
                Picker(L("Bahasa"), selection: $language.choice) {
                    Text(L("Ikuti sistem")).tag(AppLanguage.system)
                    // Nama bahasa selalu dalam bahasanya sendiri.
                    Text(verbatim: "Bahasa Indonesia").tag(AppLanguage.indonesian)
                    Text(verbatim: "English").tag(AppLanguage.english)
                }
                .labelsHidden().fixedSize()
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(L("Hasil menetap di atas layar")).fontWeight(.medium)
                Picker(L("Hasil menetap di atas layar"), selection: $preferences.retention) {
                    Text(L("Sampai dihapus")).tag(PanelRetention.forever)
                    Text(L("1 jam")).tag(PanelRetention.hour)
                    Text(L("10 detik")).tag(PanelRetention.tenSeconds)
                }
                .pickerStyle(.segmented).labelsHidden()
                if preferences.retention != .forever {
                    Text(L("Hanya tampilannya yang hilang. File tetap ada, dan hasil yang belum disimpan tetap di panel."))
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            Toggle(L("Panel ringkas dulu, terbuka saat kursor diarahkan ke sana"), isOn: $preferences.compactFirst)
                .toggleStyle(.switch).tint(Theme.settingsTint)
            Toggle(L("Buka otomatis saat login"), isOn: Binding(
                get: { model.loginStatus == .enabled || model.loginStatus == .requiresApproval }, set: { model.setOpenAtLogin($0) }))
                .toggleStyle(.switch)
                .tint(Color(nsColor: Theme.settingsGreen))
            if model.loginStatus == .requiresApproval {
                HStack {
                    Text(L("Perlu disetujui di System Settings, bagian Login Items.")).foregroundStyle(.secondary)
                    Button(L("Buka Login Items")) { SMAppService.openSystemSettingsLoginItems() }
                }
            }
            if let version = Self.version {
                Text(L("Versi \(version)")).font(.system(size: 12)).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
        .task {
            // Status izin dan pintasan berubah di luar app, jadi dicek berkala selama window terbuka.
            while !Task.isCancelled {
                model.refresh()
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
    }

    private var permissionBanner: some View {
        Banner(title: L("Izin rekam layar belum aktif"),
               text: L("Tekan Minta Izin. Jika popup tidak muncul, buka System Settings, lalu nyalakan SnapCraft di Privacy & Security, bagian Screen & System Audio Recording. Setelah itu buka ulang SnapCraft.")) {
            VStack(spacing: 8) {
                Button(L("Minta Izin")) { ScreenPermission.request() }.buttonStyle(DarkButton())
                Button(L("Buka System Settings")) { SystemSettingsLink.openScreenRecording() }.buttonStyle(DarkButton())
                Button(L("Buka Ulang SnapCraft")) { AppRelauncher.relaunch() }.buttonStyle(DarkButton())
            }
        }
    }

    private var hotKeyList: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 0) {
                ForEach(HotKeyAction.allCases, id: \.self) { action in
                    if action != HotKeyAction.allCases.first { Divider() }
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(action.title).fontWeight(.medium)
                            if let error = model.hotKeyErrors[action] { Text(error).font(.system(size: 12)).foregroundStyle(.red) }
                        }
                        Spacer()
                        KeyRecorder(title: action.title, combo: model.hotKeys[action],
                                    onRecording: { model.recording($0) }, onRecord: { model.assign($0, to: action) })
                            .fixedSize()
                    }
                    .frame(minHeight: 52)
                }
            }
            .padding(.horizontal, 20)
            .background(Color(nsColor: .quaternarySystemFill), in: RoundedRectangle(cornerRadius: 14))
            HStack {
                Text(L("Klik pintasan untuk mengubahnya, Esc untuk batal.")).font(.system(size: 12)).foregroundStyle(.secondary)
                Spacer()
                Button(L("Kembalikan Default")) { model.resetHotKeys() }.disabled(model.hotKeys == HotKeySettings())
            }
        }
    }
}

private struct Banner<Actions: View>: View {
    let title: String
    let text: String
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).fontWeight(.semibold)
                Text(text).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            actions.fixedSize()
        }
        .foregroundStyle(Color(nsColor: Theme.onAccent))
        .padding(20)
        .background(Color(red: 1, green: 0.89, blue: 0.66), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct DarkButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 34)
            .background(Color(nsColor: Theme.onAccent).opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 9))
    }
}
