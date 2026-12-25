import CoreGraphics
import Foundation

/// Menyambung frame dari area yang discroll menjadi satu gambar panjang.
/// Tiap baris diringkas menjadi rata-rata abu-abu per kolom, lalu dicari pergeseran yang membuat dua frame cocok.
/// Tidak thread-safe: panggil dari satu antrean saja.
public final class Stitcher {
    public enum Step: Equatable, Sendable {
        case started
        /// Baris baru yang ditambahkan di bawah.
        case added(Int)
        /// Tidak ada yang baru: frame duplikat, scroll balik ke atas, atau hanya animasi kecil.
        case unchanged
        /// Frame tidak tumpang tindih dengan yang sudah ada, biasanya karena scroll terlalu cepat.
        case lost
        /// Batas ukuran tercapai; hasil sampai di sini tetap utuh.
        case full
    }

    static let columns = 48
    /// Selisih rata-rata abu-abu yang masih dianggap sama.
    private static let tolerance = 6
    private static let minScore = 0.75
    private static let minRows = 12

    struct Signature { var cells: [UInt8] }
    struct Match: Equatable { let shift: Int; let header: Int; let footer: Int }
    enum Comparison: Equatable { case same, moved(Match), unknown }

    public let width: Int
    /// Tinggi satu frame.
    public let height: Int
    /// Tinggi hasil sejauh ini.
    public private(set) var rows = 0
    /// Frame terakhir tidak tersambung, jadi mungkin ada bagian yang hilang.
    public private(set) var isLost = false

    private let maxRows: Int
    private let rowBytes: Int
    private let canvas: UnsafeMutableRawPointer
    private var last = (signature: Signature(cells: []), position: 0)
    /// Frame paling bawah; dicoba juga supaya scroll balik yang cepat tidak memutus sambungan.
    private var deepest = (signature: Signature(cells: []), position: 0)

    /// `limit` dalam byte. Memori baru benar-benar terpakai saat ditulisi.
    public init?(width: Int, height: Int, limit: Int = 400_000_000) {
        guard width >= 8, height >= 1 else { return nil }
        let capacity = max(height, min(limit / (width * 4), 60_000))
        guard let memory = malloc(capacity * width * 4) else { return nil }
        self.width = width
        self.height = height
        maxRows = capacity
        rowBytes = width * 4
        canvas = memory
    }

    deinit { free(canvas) }

    /// `pixels`: BGRA 8 bit, baris pertama di atas, sebesar `width` x `height`.
    public func add(_ pixels: UnsafeRawPointer, bytesPerRow: Int) -> Step {
        let signature = sign(pixels, bytesPerRow: bytesPerRow)
        guard rows > 0 else {
            copy(pixels, bytesPerRow: bytesPerRow, from: 0, to: 0)
            rows = height
            last = (signature, 0)
            deepest = last
            return .started
        }
        var anchor = last, found = compare(last.signature, signature)
        if found == .unknown, deepest.position != last.position {
            anchor = deepest
            found = compare(deepest.signature, signature)
        }
        switch found {
        case .unknown:
            isLost = true
            return .lost
        case .same:
            // Acuan tidak diganti, supaya scroll yang sangat pelan tetap terkumpul.
            isLost = false
            last = anchor
            return .unchanged
        case .moved(let match):
            isLost = false
            let position = anchor.position + match.shift, added = position - deepest.position
            guard added > 0 else { last = (signature, position); return .unchanged }
            // Isi yang tidak muat tidak ditulis; acuan dibiarkan supaya hasil tetap konsisten.
            guard position + height <= maxRows else { return .full }
            last = (signature, position)
            deepest = last
            // Frame baru menimpa sampai seperempat layar di atas sambungan. Footer atau tombol mengambang
            // dari frame lama ikut tertutup, dan header sticky dari frame baru tidak pernah dipakai.
            let edge = height - added
            let start = min(edge - match.footer, max(match.header, height / 4, edge - height / 4))
            copy(pixels, bytesPerRow: bytesPerRow, from: max(0, start), to: position)
            rows = position + height
            return .added(added)
        }
    }

    /// Hasil akhir. Memori kanvas dipakai langsung, jadi jangan panggil `add` setelah ini.
    public func makeImage(colorSpace: CGColorSpace) -> CGImage? {
        guard rows > 0 else { return nil }
        trimBounce()
        let owner = Unmanaged.passRetained(self)
        guard let provider = CGDataProvider(dataInfo: owner.toOpaque(), data: canvas, size: rows * rowBytes, releaseData: { info, _, _ in
            if let info { Unmanaged<Stitcher>.fromOpaque(info).release() }
        }) else { owner.release(); return nil }
        let format = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        return CGImage(width: width, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: rowBytes, space: colorSpace,
                       bitmapInfo: CGBitmapInfo(rawValue: format), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    /// Pantulan di ujung halaman sempat memperlihatkan ruang kosong; dibuang jika halaman sudah kembali.
    private func trimBounce() {
        let end = last.position + height
        guard !isLost, last.position < deepest.position, rows - end < height / 2 else { return }
        let first = canvas + end * rowBytes
        for y in end..<rows {
            let row = (canvas + y * rowBytes).assumingMemoryBound(to: UInt32.self), color = first.load(as: UInt32.self)
            for x in 0..<(width * 94 / 100) where row[x] != color { return }
        }
        rows = end
    }

    private func copy(_ pixels: UnsafeRawPointer, bytesPerRow: Int, from start: Int, to position: Int) {
        for y in start..<height { memcpy(canvas + (position + y) * rowBytes, pixels + y * bytesPerRow, rowBytes) }
    }

    // MARK: Pencocokan

    /// Tepi kanan diabaikan karena scrollbar bergerak dengan kecepatan lain.
    func sign(_ pixels: UnsafeRawPointer, bytesPerRow: Int) -> Signature {
        let n = Self.columns, usable = max(n, width * 96 / 100), step = max(1, usable / (n * 24))
        var cells = [UInt8](repeating: 0, count: height * n)
        let bounds = (0...n).map { min(width, $0 * usable / n) }
        cells.withUnsafeMutableBufferPointer { out in
            for y in 0..<height {
                let row = (pixels + y * bytesPerRow).assumingMemoryBound(to: UInt8.self)
                for c in 0..<n {
                    var sum = 0, count = 0, x = bounds[c]
                    while x < bounds[c + 1] {
                        let p = row + x * 4
                        sum += Int(p[0]) * 29 + Int(p[1]) * 150 + Int(p[2]) * 77
                        count += 1
                        x += step
                    }
                    out[y * n + c] = count > 0 ? UInt8((sum / count) >> 8) : 0
                }
            }
        }
        return Signature(cells: cells)
    }

    /// Pergeseran positif berarti isi naik, yaitu user scroll ke bawah.
    func compare(_ old: Signature, _ new: Signature) -> Comparison {
        if old.cells == new.cells { return .same }
        return old.cells.withUnsafeBufferPointer { a in new.cells.withUnsafeBufferPointer { b in compare(a, b) } }
    }

    private func compare(_ a: UnsafeBufferPointer<UInt8>, _ b: UnsafeBufferPointer<UInt8>) -> Comparison {
        let n = Self.columns, all = Array(0..<n)
        // Yang diam di tempat: header dan footer sticky, sidebar.
        var changedRows = [Bool](repeating: false, count: height), changes = [Int](repeating: 0, count: n)
        for y in 0..<height {
            for c in 0..<n where abs(Int(a[y * n + c]) - Int(b[y * n + c])) > Self.tolerance { changedRows[y] = true; changes[c] += 1 }
        }
        let oldInfo = informative(a, all), newInfo = informative(b, all)
        var filled = 0, still = 0
        for y in 0..<height where oldInfo[y] || newInfo[y] { filled += 1; if !changedRows[y] { still += 1 } }
        let calm = changedRows.allSatisfy { !$0 } ? 1 : filled == 0 ? 0 : Double(still) / Double(filled)
        if calm >= 0.9 { return .same }

        let active = all.filter { changes[$0] > max(1, height / 200) }
        if active.count >= 3 {
            let first = changedRows.firstIndex(of: true) ?? 0, end = (changedRows.lastIndex(of: true) ?? height - 1) + 1
            // Baris kosong yang kebetulan sama bukan bagian header atau footer.
            let header = (oldInfo[..<first].lastIndex(of: true) ?? -1) + 1
            let footer = height - (oldInfo[end...].firstIndex(of: true) ?? height)
            if let shift = search(a, b, active: active, top: header, bottom: height - footer) {
                return .moved(Match(shift: shift, header: header, footer: footer))
            }
        }
        // Sebagian besar diam: animasi atau video kecil, bukan scroll.
        return calm >= 0.7 ? .same : .unknown
    }

    /// Baris yang punya isi. Baris polos cocok dengan apa saja, jadi tidak dihitung.
    private func informative(_ s: UnsafeBufferPointer<UInt8>, _ active: [Int]) -> [Bool] {
        let n = Self.columns
        return (0..<height).map { y in
            var low = 255, high = 0
            for c in active {
                let v = Int(s[y * n + c])
                low = min(low, v)
                high = max(high, v)
                if y > 0, abs(v - Int(s[(y - 1) * n + c])) > Self.tolerance { return true }
            }
            return high - low > 10
        }
    }

    private func search(_ a: UnsafeBufferPointer<UInt8>, _ b: UnsafeBufferPointer<UInt8>, active: [Int], top: Int, bottom: Int) -> Int? {
        let n = Self.columns, reach = bottom - top - max(32, height / 8)
        guard reach > 0 else { return nil }
        let oldInfo = informative(a, active), newInfo = informative(b, active)

        /// Satu kolom boleh beda, misalnya karena kursor teks atau tombol yang berubah warna.
        func same(_ y: Int, _ z: Int) -> Bool {
            var misses = 0
            for c in active where abs(Int(a[y * n + c]) - Int(b[z * n + c])) > Self.tolerance {
                misses += 1
                if misses > 1 { return false }
            }
            return true
        }

        // Saringan cepat dengan sebagian baris, lalu nilai penuh untuk calon terbaik.
        let filled = (top..<bottom).filter { oldInfo[$0] }, stride = max(1, filled.count / 320)
        let sample = Swift.stride(from: 0, to: filled.count, by: stride).map { filled[$0] }
        var candidates: [(shift: Int, score: Double)] = []
        for shift in -reach...reach where shift != 0 {
            var seen = 0, hits = 0
            for y in sample where y - shift >= top && y - shift < bottom {
                seen += 1
                if same(y, y - shift) { hits += 1 }
            }
            guard seen > 0 else { continue }
            let score = Double(hits) / Double(seen)
            if score >= Self.minScore - 0.15 { candidates.append((shift, score)) }
        }

        var best: (shift: Int, score: Double, error: Double)?
        for (shift, _) in candidates.sorted(by: { $0.score > $1.score }).prefix(40) {
            var seen = 0, hits = 0, error = 0
            for y in max(top, top + shift)..<min(bottom, bottom + shift) where oldInfo[y] || newInfo[y - shift] {
                seen += 1
                if same(y, y - shift) { hits += 1 }
                for c in active { error += abs(Int(a[y * n + c]) - Int(b[(y - shift) * n + c])) }
            }
            guard seen >= Self.minRows else { continue }
            let item = (shift: shift, score: Double(hits) / Double(seen), error: Double(error) / Double(seen * active.count))
            guard item.score >= Self.minScore else { continue }
            guard let current = best else { best = item; continue }
            // Isi halus cocok di banyak pergeseran: pilih yang selisihnya terkecil, lalu yang paling dekat.
            if abs(item.score - current.score) > 0.05 {
                if item.score > current.score { best = item }
            } else if item.error < current.error - 0.01 || (abs(item.error - current.error) <= 0.01 && abs(shift) < abs(current.shift)) {
                best = item
            }
        }
        return best?.shift
    }
}
