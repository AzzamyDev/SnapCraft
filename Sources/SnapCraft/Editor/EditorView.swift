import SnapCore
import SwiftUI

struct EditorView: View {
    let model: EditorModel
    let actions: EditorActions
    static let topBarHeight: CGFloat = 58
    private let bar = Color(red: 0x26 / 255, green: 0x28 / 255, blue: 0x2C / 255)

    var body: some View {
        VStack(spacing: 0) {
            topBar
            EditorCanvas(model: model, actions: actions)
                .overlay(alignment: .bottom) { styleBar.padding(.bottom, 22) }
        }
        .background(Color(red: 0x1C / 255, green: 0x1D / 255, blue: 0x20 / 255))
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .frame(minWidth: 980, minHeight: 520)
    }

    private var topBar: some View {
        HStack(spacing: 2) {
            Spacer(minLength: 84)
            ForEach(EditorTool.allCases, id: \.self) { tool in
                let selected = model.tool == tool
                Button { model.tool = tool } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tool.symbol).font(.system(size: 14, weight: .medium)).frame(height: 17)
                        Text(tool.title).font(.system(size: 11, weight: .medium))
                    }
                        .foregroundStyle(selected ? Color(nsColor: Theme.onAccent) : .white)
                        .frame(minWidth: 40).padding(.horizontal, 8).frame(height: 44)
                        .background(selected ? Color(nsColor: Theme.accent) : .clear, in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .fixedSize()
                .help(tool.help)
                .accessibilityLabel(tool.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Spacer(minLength: 12)
            Button { actions.save() } label: { Label(L("Simpan"), systemImage: "square.and.arrow.down") }
                .buttonStyle(BarButton(fill: .white.opacity(0.14), text: .white)).help(L("Simpan sebagai hasil baru (⌘S)"))
            Button { actions.copy() } label: { Label(model.justCopied ? L("Tersalin") : L("Salin"), systemImage: model.justCopied ? "checkmark" : "doc.on.doc") }
                .buttonStyle(BarButton(fill: .white, text: .black)).help(L("Salin gambar jadi (⌘C)")).padding(.leading, 6)
        }
        .padding(.horizontal, 12)
        .frame(height: Self.topBarHeight)
        .background(bar)
    }

    private var styleBar: some View {
        @Bindable var model = model
        return HStack(spacing: 12) {
            if model.hasColor {
                Label(L("Warna"), systemImage: "paintpalette").foregroundStyle(.white.opacity(0.7))
                HStack(spacing: 8) {
                    ForEach(EditorModel.swatches, id: \.0) { color, label in
                        let name = L(stored: label)
                        Button { model.color = color } label: {
                            Circle().fill(Color(cgColor: color.cg())).frame(width: 22, height: 22)
                                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1))
                                .padding(3)
                                .overlay(Circle().strokeBorder(.white, lineWidth: model.color == color ? 2 : 0))
                        }
                        .buttonStyle(.plain).help(name).accessibilityLabel(name)
                        .accessibilityAddTraits(model.color == color ? .isSelected : [])
                    }
                    customColorButton
                }
                separator
            }
            if model.hasWidth {
                Label(L("Tebal"), systemImage: "lineweight").foregroundStyle(.white.opacity(0.7))
                Slider(value: $model.width, in: 1...10) { editing in if !editing { model.commit() } }
                    .controlSize(.small).tint(Color(nsColor: Theme.accent)).frame(width: 120).accessibilityLabel(L("Tebal"))
                separator
            }
            if model.document.crop != nil {
                Button { model.clearCrop() } label: { Label(L("Hapus Potongan"), systemImage: "xmark.square") }
                separator
            }
            if model.selected != nil {
                Button { model.deleteSelected() } label: { Label(L("Hapus"), systemImage: "trash") }.help(L("Hapus objek (⌫)"))
                separator
            }
            Button { model.undo() } label: { Label(L("Urungkan"), systemImage: "arrow.uturn.backward") }.disabled(!model.history.canUndo).help("⌘Z")
            Button { model.redo() } label: { Label(L("Ulangi"), systemImage: "arrow.uturn.forward") }.disabled(!model.history.canRedo).help("⇧⌘Z")
        }
        .labelStyle(BarLabel())
        .buttonStyle(TextButton())
        .font(.system(size: 12.5, weight: .medium))
        .foregroundStyle(.white)
        .padding(.horizontal, 16).frame(height: 48)
        .background(bar, in: RoundedRectangle(cornerRadius: 14))
        .fixedSize()
    }

    /// Cincin pelangi = pilih warna sendiri. Tengahnya warna custom terakhir.
    private var customColorButton: some View {
        let selected = model.usesCustomColor
        let rainbow = AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center)
        return Button { model.openColorPicker() } label: {
            ZStack {
                Circle().fill(rainbow)
                if let custom = model.customColor {
                    Circle().fill(Color(cgColor: custom.cg())).padding(4)
                } else {
                    Image(systemName: "plus").font(.system(size: 10, weight: .bold)).foregroundStyle(.white).shadow(radius: 1)
                }
            }
            .frame(width: 22, height: 22)
            .padding(3)
            .overlay(Circle().strokeBorder(.white, lineWidth: selected ? 2 : 0))
        }
        .buttonStyle(.plain).help(L("Warna custom")).accessibilityLabel(L("Warna custom"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var separator: some View { Rectangle().fill(.white.opacity(0.18)).frame(width: 1, height: 20) }
}

private struct BarButton: ButtonStyle {
    let fill: Color
    let text: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 12.5, weight: .semibold)).foregroundStyle(text).fixedSize()
            .padding(.horizontal, 14).frame(height: 32)
            .background(fill, in: RoundedRectangle(cornerRadius: 8))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private struct BarLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) { configuration.icon; configuration.title }
    }
}

private struct TextButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.padding(.horizontal, 6).frame(height: 30).contentShape(Rectangle())
            .opacity(!enabled ? 0.35 : configuration.isPressed ? 0.6 : 1)
    }
}
