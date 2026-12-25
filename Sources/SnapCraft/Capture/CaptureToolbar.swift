import SwiftUI
import SnapCore

enum CaptureMode: CaseIterable {
    case area, window, fullScreen

    var title: String { L(stored: label) }

    /// Yang dicatat bersama hasil, tidak ikut berubah bahasa.
    var label: String {
        switch self {
        case .area: return "Area"
        case .window: return "Window"
        case .fullScreen: return "Layar penuh"
        }
    }

    var symbol: String {
        switch self {
        case .area: return "rectangle.dashed"
        case .window: return "macwindow"
        case .fullScreen: return "display"
        }
    }

    var next: CaptureMode {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }
}

/// Yang dilakukan dengan bagian layar yang dipilih.
enum CapturePurpose { case screenshot, recording, text, scroll }

@MainActor @Observable
final class OverlayState {
    var mode: CaptureMode
    var isDragging = false
    var purpose: CapturePurpose
    let showsToolbar: Bool

    init(mode: CaptureMode, showsToolbar: Bool, purpose: CapturePurpose) {
        self.mode = mode; self.showsToolbar = showsToolbar; self.purpose = purpose
    }

    var hint: String {
        let verb: String, drag: String
        switch purpose {
        case .screenshot: (verb, drag) = (L("mengambil"), L("memilih area"))
        case .recording: (verb, drag) = (L("merekam"), L("merekam area"))
        case .scroll: (verb, drag) = (L("mulai scroll"), L("memilih area yang akan discroll"))
        case .text: (verb, drag) = (L("menyalin teks"), L("memilih area berisi teks"))
        }
        switch mode {
        case .area:
            return isDragging ? L("Lepas mouse untuk \(verb). Esc untuk batal.")
                : L("Seret untuk \(drag). Spasi untuk window, Esc untuk batal.")
        case .window: return L("Klik window untuk \(verb). Spasi untuk area, Esc untuk batal.")
        case .fullScreen: return L("Klik layar atau tekan Return untuk \(verb). Esc untuk batal.")
        }
    }
}

struct CaptureToolbar: View {
    let state: OverlayState
    let select: (CaptureMode) -> Void
    let toggle: (CapturePurpose) -> Void

    var body: some View {
        VStack(spacing: 10) {
            if state.showsToolbar {
                HStack(spacing: 4) {
                    ForEach(CaptureMode.allCases, id: \.self) { mode in button(mode) }
                    Rectangle().fill(.white.opacity(0.2)).frame(width: 1, height: 30).padding(.horizontal, 4)
                    scrollButton
                    textButton
                    recordButton
                }
                .padding(6)
                .background(.black, in: RoundedRectangle(cornerRadius: 14))
            }
            Text(state.hint)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(.black.opacity(0.65), in: Capsule())
        }
        .frame(width: 520)
    }

    /// Sakelar: menentukan apa yang dilakukan dengan pilihan berikutnya. Mati semua = screenshot.
    private var scrollButton: some View {
        cell("arrow.up.and.down.text.horizontal", "Scroll", selected: state.purpose == .scroll, fill: Color(nsColor: Theme.accent), text: Color(nsColor: Theme.onAccent)) { toggle(.scroll) }
            .accessibilityHint(L("Sambung isi yang discroll menjadi satu gambar panjang"))
    }

    private var textButton: some View {
        cell("text.viewfinder", L("Teks"), selected: state.purpose == .text, fill: Color(nsColor: Theme.accent), text: Color(nsColor: Theme.onAccent)) { toggle(.text) }
            .accessibilityHint(L("Salin teks dari pilihan berikutnya"))
    }

    private var recordButton: some View {
        cell("record.circle", L("Rekam"), selected: state.purpose == .recording, fill: Color(nsColor: Theme.recording), text: .white) { toggle(.recording) }
            .accessibilityHint(L("Rekam pilihan berikutnya, bukan screenshot"))
    }

    private func button(_ mode: CaptureMode) -> some View {
        cell(mode.symbol, mode.title, selected: state.mode == mode, fill: Color(nsColor: Theme.accent), text: Color(nsColor: Theme.onAccent)) { select(mode) }
    }

    private func cell(_ symbol: String, _ title: String, selected: Bool, fill: Color, text: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 15))
                Text(title).font(.system(size: 10, weight: .medium))
            }
            .frame(width: 76, height: 46)
            .foregroundStyle(selected ? text : .white)
            .background(selected ? fill : .clear, in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
