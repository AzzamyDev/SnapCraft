import SnapCore
import SwiftUI

/// Kontrol selama scrolling capture, menempel di notch dan tidak ikut terambil.
struct ScrollBar: View {
    let scroller: ScrollController
    let layout: NotchLayout

    private var shape: AnyShape {
        layout.hasNotch
            ? AnyShape(UnevenRoundedRectangle(bottomLeadingRadius: 14, bottomTrailingRadius: 14, style: .continuous))
            : AnyShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var isFinishing: Bool { scroller.state == .finishing }

    private var hint: String {
        if isFinishing { return L("Menyimpan") }
        return scroller.isLost ? L("Terlalu cepat. Scroll balik sedikit.") : L("Scroll ke bawah perlahan, lalu tekan centang.")
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.up.and.down.text.horizontal").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color(nsColor: Theme.accent))
                    Text(verbatim: "\(scroller.rows.formatted(.number.locale(Localization.shared.locale))) px").font(.system(size: 12, weight: .semibold).monospacedDigit())
                }
                .fixedSize()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L("Tinggi hasil \(scroller.rows) piksel"))
                Spacer(minLength: layout.notchWidth)
                button("xmark", L("Batal"), fill: .white.opacity(0.18), text: .white) { scroller.cancel() }
                button("checkmark", L("Selesai"), fill: Color(nsColor: Theme.accent), text: Color(nsColor: Theme.onAccent)) { scroller.finish() }
            }
            .padding(.leading, 14).padding(.trailing, 12)
            .frame(height: layout.scrollFrame.height - NotchLayout.hintHeight)
            HStack(spacing: 5) {
                if scroller.isLost, !isFinishing { Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10)) }
                Text(hint).font(.system(size: 11, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(scroller.isLost && !isFinishing ? Color(nsColor: Theme.accent) : .white.opacity(0.75))
            .frame(height: NotchLayout.hintHeight, alignment: .top)
        }
        .frame(width: layout.scrollFrame.width, height: layout.scrollFrame.height)
        .background(.black, in: shape)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    private func button(_ symbol: String, _ title: String, fill: Color, text: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(text)
                .frame(width: 32, height: 26)
                .background(fill, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).pointerCursor()
        .disabled(isFinishing)
        .opacity(isFinishing ? 0.4 : 1)
        .help(title)
        .accessibilityLabel(title)
    }
}
