import SwiftUI

struct RecordingView: View {
    @Bindable var preferences: RecordingPreferences

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Rekam layar").font(.system(size: 26, weight: .bold))
            VStack(spacing: 0) {
                Row("Frame per detik") {
                    Picker("Frame per detik", selection: $preferences.fps) {
                        Text("30 fps").tag(30)
                        Text("60 fps").tag(60)
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                Divider()
                Row("Tampilkan kursor") {
                    Toggle("Tampilkan kursor", isOn: $preferences.showsCursor).labelsHidden().toggleStyle(.switch).tint(Theme.settingsTint)
                }
            }
            .card()
            Text("Hasil berupa MP4 tanpa suara. Mulai lewat Toolbar capture, lalu nyalakan Rekam, atau lewat menu SnapCraft. Jeda dan berhenti lewat kontrol di notch, yang tidak ikut terekam.")
                .font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
