import SnapCore
import SwiftUI

struct StorageView: View {
    @Bindable var store: ShotStore

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(L("Folder penyimpanan")).font(.system(size: 26, weight: .bold))
            VStack(spacing: 0) {
                folderRow("Screenshot", .image)
                Divider()
                folderRow(L("Rekaman layar"), .video)
                Divider()
                folderRow("Scrolling capture", .scroll)
            }
            .card()

            VStack(spacing: 0) {
                Row(L("Simpan otomatis setelah capture")) {
                    Toggle(L("Simpan otomatis setelah capture"), isOn: $store.settings.autoSave).labelsHidden().toggleStyle(.switch).tint(Theme.settingsTint)
                }
                Divider()
                Row(L("Buat subfolder")) {
                    Picker(L("Buat subfolder"), selection: $store.settings.subfolder) {
                        Text(L("Tidak ada")).tag(SubfolderStyle.none)
                        Text(L("Per bulan")).tag(SubfolderStyle.month)
                        Text(L("Per hari")).tag(SubfolderStyle.day)
                        Text(L("Per aplikasi")).tag(SubfolderStyle.app)
                    }.labelsHidden().fixedSize()
                }
                Divider()
                Row(L("Nama file")) {
                    Picker(L("Nama file"), selection: $store.settings.naming) {
                        Text(L("Tanggal dan jam")).tag(NameStyle.dateTime)
                        Text(L("Aplikasi dan tanggal")).tag(NameStyle.appDate)
                        Text(L("Nomor urut")).tag(NameStyle.sequence)
                    }.labelsHidden().fixedSize()
                }
                Divider()
                Row(L("Pindahkan ke Trash setelah")) {
                    Picker(L("Pindahkan ke Trash setelah"), selection: $store.settings.cleanupDays) {
                        Text(L("Tidak pernah")).tag(0)
                        Text(L("30 hari")).tag(30)
                        Text(L("90 hari")).tag(90)
                    }.labelsHidden().fixedSize()
                }
            }
            .card()

            if !store.settings.autoSave {
                Text(L("Hasil menunggu di panel sampai Anda menekan Simpan.")).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Contoh hasil")).font(.system(size: 12)).foregroundStyle(.secondary)
                Text(tilde(FileNaming.example(store.settings, root: store.effectiveFolder(.image), date: Date(), app: "Safari")))
                    .fontWeight(.medium).textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 14).card(Theme.settingsTint.opacity(0.16))
        }
    }

    private func folderRow(_ title: String, _ kind: MediaKind) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                Image(systemName: "folder.fill").font(.system(size: 22)).foregroundStyle(Theme.settingsTint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).fontWeight(.medium)
                    Text(tilde(store.effectiveFolder(kind).path)).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer()
                if store.usesCustomFolder(kind) { Button(L("Pakai Default")) { store.chooseFolder(nil, for: kind) } }
                Button(L("Buka")) { store.openFolder(kind) }.accessibilityLabel(L("Buka folder \(title) di Finder"))
                Button(L("Ganti…")) {
                    if let url = ShotStore.pickFolder(message: L("Pilih folder untuk \(title.lowercased())."), start: store.effectiveFolder(kind)) { store.chooseFolder(url, for: kind) }
                }
                .accessibilityLabel(L("Ganti folder \(title)"))
            }
            if store.folderMissing(kind) {
                Text(L("Folder pilihan tidak ditemukan. Sementara ini hasil disimpan ke folder default.")).font(.system(size: 12)).foregroundStyle(.red)
            }
        }
        .padding(.vertical, 13)
    }

    private func tilde(_ path: String) -> String { (path as NSString).abbreviatingWithTildeInPath }
}

struct Row<Content: View>: View {
    let title: String
    let content: Content
    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }
    var body: some View {
        HStack { Text(title).fontWeight(.medium); Spacer(); content }.frame(minHeight: 50)
    }
}

extension View {
    func card(_ color: Color = Color(nsColor: .quaternarySystemFill)) -> some View {
        padding(.horizontal, 20).background(color, in: RoundedRectangle(cornerRadius: 14))
    }
}

extension Theme {
    static let settingsTint = Color(nsColor: settingsGreen)
}
