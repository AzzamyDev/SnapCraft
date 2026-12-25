import Foundation

public struct RecognizedLine: Equatable, Sendable {
    public let text: String
    /// Piksel gambar, y ke bawah.
    public let frame: CGRect
    public init(_ text: String, _ frame: CGRect) { self.text = text; self.frame = frame }
}

public enum TextLayout {
    /// Urutkan potongan teks: kolom demi kolom, lalu baris demi baris. Potongan yang sebaris disatukan.
    public static func readingOrder(_ pieces: [RecognizedLine]) -> [RecognizedLine] {
        if let gutter = gutter(in: pieces) {
            return readingOrder(pieces.filter { $0.frame.midX < gutter }) + readingOrder(pieces.filter { $0.frame.midX >= gutter })
        }
        var rows: [[RecognizedLine]] = []
        for piece in pieces.sorted(by: { $0.frame.midY < $1.frame.midY }) {
            if let last = rows.last, last.contains(where: { $0.frame.minY < piece.frame.midY && piece.frame.midY < $0.frame.maxY && $0.frame.minY < $0.frame.maxY })
                && !last.contains(where: { $0.frame.insetBy(dx: piece.frame.height * 0.3, dy: 0).intersects(piece.frame) }) {
                rows[rows.count - 1].append(piece)
            } else {
                rows.append([piece])
            }
        }
        return rows.map { row in
            let sorted = row.sorted { $0.frame.minX < $1.frame.minX }
            return RecognizedLine(sorted.map(\.text).joined(separator: " "), sorted.dropFirst().reduce(sorted[0].frame) { $0.union($1.frame) })
        }
    }

    /// Celah tegak di antara dua kolom paragraf. Tabel dan daftar pengaturan (isi pendek) tetap dibaca per baris.
    private static func gutter(in pieces: [RecognizedLine]) -> CGFloat? {
        guard pieces.count >= 6 else { return nil }
        let height = median(pieces.map(\.frame.height))
        var edge = -CGFloat.infinity
        for piece in pieces.sorted(by: { $0.frame.minX < $1.frame.minX }) {
            if piece.frame.minX - edge > height, edge > -.infinity {
                let x = (edge + piece.frame.minX) / 2
                let left = pieces.filter { $0.frame.midX < x }, right = pieces.filter { $0.frame.midX >= x }
                if [left, right].allSatisfy({ $0.count >= 3 && median($0.map(\.frame.width)) > height * 8 }) { return x }
            }
            edge = max(edge, piece.frame.maxX)
        }
        return nil
    }

    private static func median(_ values: [CGFloat]) -> CGFloat { values.sorted()[values.count / 2] }

    /// Urutan dipertahankan. Jarak yang jauh lebih besar dari tinggi baris jadi baris kosong.
    public static func join(_ lines: [RecognizedLine]) -> String {
        var result = "", last: CGRect?
        for line in lines {
            let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            if let last {
                let gap = line.frame.minY - last.maxY
                result += gap > max(last.height, line.frame.height) * 1.2 ? "\n\n" : "\n"
            }
            result += text
            last = line.frame
        }
        return result
    }

    /// Satu baris singkat untuk pemberitahuan.
    public static func summary(_ text: String, limit: Int = 60) -> String {
        let flat = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return flat.count > limit ? flat.prefix(limit - 1) + "…" : flat
    }
}
