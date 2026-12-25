import CoreGraphics
import Foundation

/// Mengubah peta peluang teks (PP-OCR DB) menjadi kotak baris. Teks di layar selalu datar, jadi kotaknya tidak miring.
public enum TextDetection {
    public static func boxes(_ map: UnsafeBufferPointer<Float>, width: Int, height: Int,
                             threshold: Float = 0.3, boxThreshold: Float = 0.5, unclip: CGFloat = 1.6) -> [CGRect] {
        var mask = [Bool](repeating: false, count: width * height)
        // Dilasi 2 x 2, supaya huruf yang nyaris bersentuhan jadi satu baris.
        for y in 0..<height {
            for x in 0..<width where map[y * width + x] > threshold {
                mask[y * width + x] = true
                if x + 1 < width { mask[y * width + x + 1] = true }
                if y + 1 < height { mask[(y + 1) * width + x] = true }
                if x + 1 < width, y + 1 < height { mask[(y + 1) * width + x + 1] = true }
            }
        }
        var result: [CGRect] = [], stack: [Int] = []
        for start in mask.indices where mask[start] {
            mask[start] = false
            stack.append(start)
            var x0 = width, x1 = 0, y0 = height, y1 = 0
            while let i = stack.popLast() {
                let x = i % width, y = i / width
                x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
                for ny in max(0, y - 1)...min(height - 1, y + 1) {
                    for nx in max(0, x - 1)...min(width - 1, x + 1) where mask[ny * width + nx] {
                        mask[ny * width + nx] = false
                        stack.append(ny * width + nx)
                    }
                }
            }
            let w = CGFloat(x1 - x0), h = CGFloat(y1 - y0)
            guard min(w, h) >= 3 else { continue }
            var sum: Float = 0
            for y in y0...y1 { for x in x0...x1 { sum += map[y * width + x] } }
            guard sum / Float((x1 - x0 + 1) * (y1 - y0 + 1)) >= boxThreshold else { continue }
            // Model menandai inti teks yang diciutkan; kembalikan ke ukuran penuh.
            let grow = w * h * unclip / (2 * (w + h))
            result.append(CGRect(x: CGFloat(x0) - grow, y: CGFloat(y0) - grow, width: w + 2 * grow, height: h + 2 * grow)
                .intersection(CGRect(x: 0, y: 0, width: width, height: height)))
        }
        return result
    }
}

/// Pembacaan CTC: ambil kelas terkuat per langkah, buang ulangan dan kosong (kelas 0).
public enum CTC {
    public static func decode(_ scores: UnsafeBufferPointer<Float>, steps: Int, classes: Int, keys: [String]) -> (text: String, confidence: Float) {
        var text = "", total: Float = 0, count = 0, previous = 0
        for step in 0..<steps {
            var best = 0, value = scores[step * classes]
            for c in 1..<classes where scores[step * classes + c] > value { best = c; value = scores[step * classes + c] }
            if best != 0, best != previous {
                // Kelas terakhir setelah kamus adalah spasi.
                text += best <= keys.count ? keys[best - 1] : " "
                total += value
                count += 1
            }
            previous = best
        }
        return (text, count == 0 ? 0 : total / Float(count))
    }
}
