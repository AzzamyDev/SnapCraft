import SnapCore
import SwiftUI

struct StorageView: View {
    @Bindable var store: ShotStore

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Folder penyimpanan").font(.system(size: 26, weight: .bold))
            VStack(spacing: 0) {
                folderRow("Screenshot", .image)
                Divider()
                folderRow("Rekaman layar", .video)
                Divider()
                folderRow("Scrolling capture", .scroll)
            }
            .card()

            VStack(spacing: 0) {
                Row("Simpan otomatis setelah capture") {
                    Toggle("Simpan otomatis setelah capture", isOn: $store.settings.autoSave).labelsHidden().toggleStyle(.switch).tint(Theme.settingsTint)
                }
                Divider()
                Row("Buat subfolder") {
                    Picker("Buat subfolder", selection: $store.settings.subfolder) {
                        Text("Tidak ada").tag(SubfolderStyle.none)
                        Text("Per bulan").tag(SubfolderStyle.month)
                        Text("Per hari").tag(SubfolderStyle.day)
                        Text("Per aplikasi").tag(SubfolderStyle.app)
                    }.labelsHidden().fixedSize()
                }
                Divider()
                Row("Nama file") {
                    Picker("Nama file", selection: $store.settings.naming) {
                        Text("Tanggal dan jam").tag(NameStyle.dateTime)
                        Text("Aplikasi dan tanggal").tag(NameStyle.appDate)
                        Text("Nomor urut").tag(NameStyle.sequence)
                    }.labelsHidden().fixedSize()
                }
                Divider()
                Row("Pindahkan ke Trash setelah") {
                    Picker("Pindahkan ke Trash setelah", selection: $store.settings.cleanupDays) {
                        Text("Tidak pernah").tag(0)
                        Text("30 hari").tag(30)
                        Text("90 hari").tag(90)
                    }.labelsHidden().fixedSize()
                }
            }
            .card()

            if !store.settings.autoSave {
                Text("Hasil menunggu di panel sampai Anda menekan Simpan.").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Contoh hasil").font(.system(size: 12)).foregroundStyle(.secondary)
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
                if store.usesCustomFolder(kind) { Button("Pakai Default") { store.chooseFolder(nil, for: kind) } }
                Button("Buka") { store.openFolder(kind) }.accessibilityLabel("Buka folder \(title) di Finder")
                Button("Ganti…") {
                    if let url = ShotStore.pickFolder(message: "Pilih folder untuk \(title.lowercased()).", start: store.effectiveFolder(kind)) { store.chooseFolder(url, for: kind) }
                }
                .accessibilityLabel("Ganti folder \(title)")
            }
            if store.folderMissing(kind) {
                Text("Folder pilihan tidak ditemukan. Sementara ini hasil disimpan ke folder default.").font(.system(size: 12)).foregroundStyle(.red)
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
