import AppKit
import COnnx
import SnapCore

/// PP-OCRv6 lewat ONNX Runtime: cari baris teks, lalu baca tiap baris.
/// Dijalankan di proses terpisah, lihat OCRHelper.
struct PaddleOCR {
    struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    let library: URL
    let folder: URL

    static var bundled: PaddleOCR? {
        guard let resources = Bundle.main.resourceURL, let frameworks = Bundle.main.privateFrameworksURL else { return nil }
        return PaddleOCR(library: frameworks.appending(path: "libonnxruntime.dylib"), folder: resources.appending(path: "OCR"))
    }

    private static let maxSide: CGFloat = 3000
    private static let minSide: CGFloat = 736
    private static let lineHeight = 48
    /// Gambar yang lebih tinggi dibaca per ubin supaya teksnya tidak mengecil.
    private static let tileHeight = 2400
    private static let tileOverlap = 160
    private static let batch = 6

    func recognize(_ image: CGImage) throws -> [RecognizedLine] {
        let boxes = try CGFloat(image.height) > Self.maxSide ? detectTiles(image) : detect(image)
        guard !boxes.isEmpty else { return [] }
        let keys = try String(contentsOf: folder.appending(path: "keys.txt"), encoding: .utf8).components(separatedBy: "\n")
        let model = try Model(library: library, url: folder.appending(path: "rec.onnx"))
        var lines: [RecognizedLine] = []
        // Lebar yang mirip dikelompokkan supaya bantalannya sedikit.
        let sorted = boxes.sorted { $0.width / $0.height < $1.width / $1.height }
        for start in stride(from: 0, to: sorted.count, by: Self.batch) {
            try Task.checkCancellation()
            lines += try read(Array(sorted[start..<min(start + Self.batch, sorted.count)]), of: image, model: model, keys: keys)
        }
        return lines
    }

    // MARK: Cari baris

    /// Baris di sambungan ubin diambil dari ubin tempat baris itu utuh.
    private func detectTiles(_ image: CGImage) throws -> [CGRect] {
        var boxes: [CGRect] = [], top = 0
        while true {
            let bottom = min(image.height, top + Self.tileHeight), isLast = bottom == image.height
            guard let tile = image.cropping(to: CGRect(x: 0, y: top, width: image.width, height: bottom - top)) else { throw Failure(L("Gambar tidak bisa dibaca.")) }
            let half = CGFloat(Self.tileOverlap / 2)
            let low = top == 0 ? 0 : CGFloat(top) + half, high = isLast ? CGFloat(bottom) + 1 : CGFloat(bottom) - half
            boxes += try detect(tile).map { $0.offsetBy(dx: 0, dy: CGFloat(top)) }.filter { $0.midY >= low && $0.midY < high }
            if isLast { return boxes }
            top = bottom - Self.tileOverlap
        }
    }

    private func detect(_ image: CGImage) throws -> [CGRect] {
        // Bantalan sewarna tepi: seleksi yang mepet ke huruf tetap terbaca, dan strip tipis tidak perlu diperbesar berlebihan.
        let w = CGFloat(image.width), h = CGFloat(image.height), pad: CGFloat = 16
        let canvas = CGSize(width: w + 2 * pad, height: max(h + 2 * pad, w / 8))
        let origin = CGPoint(x: pad, y: ((canvas.height - h) / 2).rounded())
        var scale = min(1, Self.maxSide / max(canvas.width, canvas.height))
        if min(canvas.width, canvas.height) * scale < Self.minSide {
            scale = min(Self.minSide / min(canvas.width, canvas.height), Self.maxSide / max(canvas.width, canvas.height))
        }
        // Jaringannya butuh kelipatan 32.
        let width = max(32, Int((canvas.width * scale / 32).rounded()) * 32), height = max(32, Int((canvas.height * scale / 32).rounded()) * 32)
        let sx = CGFloat(width) / canvas.width, sy = CGFloat(height) / canvas.height
        var input = [Float](repeating: 0, count: 3 * width * height)
        try draw(image, from: CGRect(x: 0, y: 0, width: w, height: h),
                 to: CGRect(x: origin.x * sx, y: origin.y * sy, width: w * sx, height: h * sy), canvas: (width, height), into: &input, offset: 0, stride: width)
        let model = try Model(library: library, url: folder.appending(path: "det.onnx"))
        let output = try model.run(&input, [1, 3, height, width])
        defer { output.free() }
        guard output.shape.count == 4, output.shape[2] == height, output.shape[3] == width else { throw Failure(L("Hasil pencarian teks tidak dikenal.")) }
        let bounds = CGRect(x: 0, y: 0, width: w, height: h)
        return TextDetection.boxes(output.values, width: width, height: height).map { box in
            CGRect(x: box.minX / sx - origin.x, y: box.minY / sy - origin.y, width: box.width / sx, height: box.height / sy).intersection(bounds)
        }.filter { $0.width > 3 && $0.height > 3 }
    }

    // MARK: Baca baris

    private func read(_ boxes: [CGRect], of image: CGImage, model: Model, keys: [String]) throws -> [RecognizedLine] {
        let height = Self.lineHeight
        let widths = boxes.map { max(8, Int(($0.width / $0.height * CGFloat(height)).rounded(.up))) }
        let width = max(320, widths.max() ?? 0)
        var input = [Float](repeating: 0, count: boxes.count * 3 * height * width)
        for (i, box) in boxes.enumerated() {
            try draw(image, from: box, to: CGRect(x: 0, y: 0, width: widths[i], height: height), canvas: (widths[i], height),
                     into: &input, offset: i * 3 * height * width, stride: width)
        }
        let output = try model.run(&input, [boxes.count, 3, height, width])
        defer { output.free() }
        guard output.shape.count == 3, output.shape[0] == boxes.count, output.shape[2] >= keys.count + 1 else { throw Failure(L("Hasil pembacaan teks tidak dikenal.")) }
        let steps = output.shape[1], classes = output.shape[2]
        return boxes.enumerated().compactMap { i, box in
            let part = UnsafeBufferPointer(rebasing: output.values[(i * steps * classes)..<((i + 1) * steps * classes)])
            let result = CTC.decode(part, steps: steps, classes: classes, keys: keys)
            return result.confidence >= 0.5 ? RecognizedLine(result.text, box) : nil
        }
    }

    // MARK: Gambar ke tensor

    /// Gambar bagian `source` ke `target`, lalu tulis sebagai BGR -1...1 per kanal. Koordinat y ke bawah.
    private func draw(_ image: CGImage, from source: CGRect, to target: CGRect, canvas: (width: Int, height: Int),
                      into tensor: inout [Float], offset: Int, stride: Int) throws {
        let (w, h) = canvas
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw Failure(L("Memori tidak cukup untuk membaca gambar ini.")) }
        context.interpolationQuality = .high
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: w, height: h))
        // Seluruh gambar digeser dan diskalakan supaya `source` jatuh tepat di `target`.
        let sx = target.width / source.width, sy = target.height / source.height
        let place = CGRect(x: target.minX - source.minX * sx, y: CGFloat(h) - (target.minY - source.minY * sy) - CGFloat(image.height) * sy,
                           width: CGFloat(image.width) * sx, height: CGFloat(image.height) * sy)
        if target.width < CGFloat(w) || target.height < CGFloat(h), let corner = image.cropping(to: CGRect(x: 0, y: 0, width: 1, height: 1)) {
            context.draw(corner, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        context.draw(image, in: place)
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { throw Failure(L("Gambar tidak bisa dibaca.")) }
        let plane = stride * h
        tensor.withUnsafeMutableBufferPointer { out in
            for y in 0..<h {
                for x in 0..<w {
                    let p = (y * w + x) * 4, i = offset + y * stride + x
                    out[i] = Float(pixels[p + 2]) / 127.5 - 1
                    out[i + plane] = Float(pixels[p + 1]) / 127.5 - 1
                    out[i + 2 * plane] = Float(pixels[p]) / 127.5 - 1
                }
            }
        }
    }

    // MARK: Model

    private struct Output {
        let values: UnsafeBufferPointer<Float>
        let shape: [Int]
        func free() { values.baseAddress.map { Darwin.free(UnsafeMutablePointer(mutating: $0)) } }
    }

    private final class Model {
        private let handle: OpaquePointer

        init(library: URL, url: URL) throws {
            var error = [CChar](repeating: 0, count: 512)
            guard let handle = conx_open(library.path, url.path, &error, 512) else { throw Failure(L("Model teks tidak bisa dimuat: \(Self.text(error))")) }
            self.handle = handle
        }

        deinit { conx_close(handle) }

        func run(_ input: inout [Float], _ shape: [Int]) throws -> Output {
            var error = [CChar](repeating: 0, count: 512), output: UnsafeMutablePointer<Float>?
            var dims = [Int64](repeating: 0, count: 4), rank: Int32 = 0
            guard conx_run(handle, &input, shape.map(Int64.init), Int32(shape.count), &output, &dims, &rank, &error, 512) == 0, let output else {
                throw Failure(L("Teks gagal dibaca: \(Self.text(error))"))
            }
            let size = dims.prefix(Int(rank)).map(Int.init)
            return Output(values: UnsafeBufferPointer(start: output, count: size.reduce(1, *)), shape: size)
        }

        private static func text(_ chars: [CChar]) -> String { String(decoding: chars.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self) }
    }
}
