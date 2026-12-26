import SnapCore
import SwiftUI

struct PanelView: View {
    let state: PanelState
    let store: ShotStore
    let controller: PanelController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var size: CGSize { state.layout.size(open: state.isOpen) }
    private var shape: AnyShape {
        let bottom: CGFloat = state.isOpen ? 20 : 12
        return state.layout.hasNotch
            ? AnyShape(UnevenRoundedRectangle(bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, style: .continuous))
            : AnyShape(RoundedRectangle(cornerRadius: state.isOpen ? 20 : 18, style: .continuous))
    }

    var body: some View {
        ZStack(alignment: .top) {
            if state.isOpen { open.transition(.opacity) } else { compact.transition(.opacity) }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .background(.black)
        .clipShape(shape)
        .contentShape(shape)
        // Bukan withAnimation: jika pilihan berubah di frame yang sama, transisinya macet.
        .animation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.12), value: state.isOpen)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
    }

    // MARK: Ringkas

    private var compact: some View {
        Button { controller.setOpen(true) } label: {
            HStack(spacing: 8) {
                if let shot = store.shots.first {
                    Thumb(image: store.thumbnails[shot.id]).frame(width: 36, height: 24).clipShape(RoundedRectangle(cornerRadius: 5))
                        .task(id: shot.id) { await store.loadThumbnail(shot.id) }
                    if !state.layout.hasNotch {
                        Text(L(stored: shot.label)).font(.system(size: 12, weight: .semibold))
                        Text(verbatim: "\(shot.width) × \(shot.height)").font(.system(size: 11)).foregroundStyle(.white.opacity(0.65))
                    }
                }
                Spacer(minLength: state.layout.notchWidth)
                Text("\(store.shots.count)").font(.system(size: 12, weight: .semibold)).monospacedDigit()
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).pointerCursor()
        .accessibilityLabel(L("Buka panel, \(store.shots.count) hasil"))
    }

    // MARK: Terbuka

    private var open: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(L("\(store.shots.count) hasil")).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                    Button { controller.clear() } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 10))
                            Text(L("Bersihkan"))
                        }
                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.8)).frame(maxHeight: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).pointerCursor()
                    .help(L("Kosongkan panel. File yang sudah tersimpan tidak dihapus; yang belum disimpan masuk Trash."))
                    .accessibilityHint(L("Kosongkan panel. File yang sudah tersimpan tidak dihapus"))
                }
                .fixedSize()
                Spacer(minLength: state.layout.notchWidth)
                Button { controller.setOpen(false) } label: {
                    HStack(spacing: 4) {
                        Text(L("Ciutkan"))
                        Image(systemName: "chevron.up").font(.system(size: 9, weight: .bold))
                    }
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.8)).frame(maxHeight: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain).pointerCursor()
                Button { controller.dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.8))
                        .frame(width: 24).frame(maxHeight: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain).pointerCursor()
                .padding(.leading, 6).padding(.trailing, -6)
                .help(L("Tutup panel. Hasil tidak dihapus; buka lagi lewat menu SnapCraft."))
                .accessibilityLabel(L("Tutup panel"))
            }
            .padding(.horizontal, 16)
            .frame(height: state.layout.headerHeight)
            thumbnails.padding(.top, 4)
            Group { if state.isConfirmingDelete { confirmation } else { actions } }
                .padding(.horizontal, 14)
                .frame(height: 54)
        }
    }

    private var thumbnails: some View {
        let width = (state.layout.size(open: true).width - 28 - 16) / 3
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    ForEach(store.shots) { shot in
                        let selected = shot.id == state.selected
                        Thumb(image: store.thumbnails[shot.id])
                            .frame(width: width, height: 70)
                            .overlay(alignment: .bottomTrailing) {
                                if let duration = shot.duration {
                                    HStack(spacing: 3) { Image(systemName: "play.fill").font(.system(size: 8)); Text(Clock.text(duration)) }
                                        .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                                        .padding(.horizontal, 6).padding(.vertical, 3)
                                        .background(.black.opacity(0.7), in: Capsule()).padding(6)
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: Theme.accent), lineWidth: selected ? 2.5 : 0))
                            .pointerCursor()
                            .overlay(ThumbnailDrag(label: L("\(L(stored: shot.label)), \(shot.width) kali \(shot.height), \(ShotAge.text(from: shot.date, now: Date()))"),
                                                   isSelected: selected, image: store.thumbnails[shot.id], url: { store.dragURL(shot.id) },
                                                   onClick: { controller.click(shot.id) }, onDragging: { controller.dragging($0) }))
                            .task { await store.loadThumbnail(shot.id) }
                            .id(shot.id)
                    }
                }
                .padding(.horizontal, 14)
            }
            .frame(height: 74)
            .onChange(of: state.selected, initial: true) { _, id in
                if let id { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(id) } }
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 6) {
            if let shot = store.shot(state.selected) {
                let isSaving = store.saving.contains(shot.id)
                VStack(alignment: .leading, spacing: 2) {
                    if let notice = store.notice {
                        Text(notice).font(.system(size: 11, weight: .medium)).foregroundStyle(Color(nsColor: Theme.accent)).lineLimit(3).help(notice)
                    } else {
                        Text(L(stored: shot.label)).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        TimelineView(.periodic(from: .now, by: 30)) { context in
                            let size = shot.duration.map { L("Durasi \(Clock.text($0))") } ?? "\(shot.width) × \(shot.height)", age = ShotAge.text(from: shot.date, now: context.date)
                            // Umur hasil disembunyikan jika tidak muat, bukan terpotong di tengah.
                            ViewThatFits(in: .horizontal) {
                                Text(verbatim: "\(size), \(age)").fixedSize()
                                Text(verbatim: size)
                            }
                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).lineLimit(1).help("\(size), \(age)")
                        }
                    }
                }
                Spacer(minLength: 4)
                Button { controller.copySelected() } label: { PanelLabel(state.justCopied ? L("Tersalin") : L("Salin"), state.justCopied ? "checkmark" : "doc.on.doc") }
                    .buttonStyle(PanelButton(primary: true)).pointerCursor()
                    .help(L("Salin ke clipboard"))
                Button { controller.saveSelected(chooseFolder: NSEvent.modifierFlags.contains(.option)) } label: {
                    PanelLabel(isSaving ? L("Menyalin") : shot.hasSavedFile ? L("Tersimpan") : L("Simpan"), shot.hasSavedFile ? "checkmark" : "square.and.arrow.down")
                }
                    .disabled(isSaving)
                    .buttonStyle(PanelButton()).pointerCursor()
                    .help(shot.hasSavedFile ? L("Tampilkan di Finder. Tahan Option untuk menyimpan ke folder lain.") : L("Simpan ke folder. Tahan Option untuk memilih folder lain."))
                    .accessibilityHint(shot.hasSavedFile ? L("Tampilkan di Finder") : L("Simpan ke folder"))
                Button { controller.editSelected() } label: { shot.kind == .video ? PanelLabel(L("Putar"), "play.fill") : PanelLabel("Edit", "pencil") }
                    .buttonStyle(PanelButton()).pointerCursor()
                    .help(shot.kind == .video ? L("Putar rekaman") : L("Tambah anotasi atau sensor"))
                if shot.kind != .video {
                    Button { controller.copyText() } label: { PanelLabel(state.isReadingText ? L("Membaca") : state.justCopiedText ? L("Tersalin") : L("Teks"), state.justCopiedText ? "checkmark" : "text.viewfinder") }
                        .disabled(state.isReadingText)
                        .buttonStyle(PanelButton()).pointerCursor()
                        .help(L("Salin teks di dalam gambar"))
                }
                Button { controller.deleteSelected() } label: { Image(systemName: "trash") }
                    .buttonStyle(PanelButton()).pointerCursor()
                    .help(L("Hapus"))
                    .accessibilityLabel(L("Hapus"))
            }
        }
    }

    private var confirmation: some View {
        HStack(spacing: 6) {
            Text(L("File sudah tersimpan. Hapus dari mana?")).font(.system(size: 12, weight: .medium)).lineLimit(2)
            Spacer(minLength: 4)
            Button(L("Panel Saja")) { controller.confirmDelete(file: false) }.buttonStyle(PanelButton(primary: true)).pointerCursor()
            Button(L("File ke Trash")) { controller.confirmDelete(file: true) }.buttonStyle(PanelButton()).pointerCursor()
            Button { state.isConfirmingDelete = false } label: { Image(systemName: "xmark") }
                .buttonStyle(PanelButton()).pointerCursor().help(L("Batal")).accessibilityLabel(L("Batal"))
        }
    }
}

private struct Thumb: View {
    let image: NSImage?
    var body: some View {
        Color(white: 0.17).overlay { if let image { Image(nsImage: image).resizable().scaledToFill() } }.clipped()
    }
}

private struct PanelLabel: View {
    let title: String
    let symbol: String
    init(_ title: String, _ symbol: String) { self.title = title; self.symbol = symbol }
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
            Text(title)
        }
    }
}

private struct PanelButton: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1).fixedSize()
            .foregroundStyle(primary ? Color(nsColor: Theme.onAccent) : .white)
            .padding(.horizontal, 9).frame(minWidth: 34, minHeight: 32)
            .background(primary ? Color(nsColor: Theme.accent) : Color(red: 0x26 / 255, green: 0x28 / 255, blue: 0x2C / 255), in: RoundedRectangle(cornerRadius: 9))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
