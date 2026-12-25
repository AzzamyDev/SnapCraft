import AppKit
import SnapCore
import Vision

/// OCR di Mac ini, tanpa jaringan.
enum TextRecognizer {
    /// String kosong berarti tidak ada teks yang ditemukan.
    static func recognize(_ data: Data, helper: URL? = Bundle.main.executableURL) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw PaddleOCR.Failure(L("Gambar tidak bisa dibaca."))
            }
            do {
                guard let helper else { throw PaddleOCR.Failure(L("App tidak menemukan dirinya sendiri.")) }
                return try OCRHelper.recognize(data, executable: helper, timeout: 30 + Double(image.height) / 500)
            } catch {
                NSLog("SnapCraft: OCR memakai cadangan Vision: \(error.localizedDescription)")
                return try await quick(image)
            }
        }.value
    }

    /// Cadangan: kurang teliti, tetapi bawaan macOS dan tidak butuh persiapan model.
    private static func quick(_ image: CGImage) async throws -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .fast
        request.usesLanguageCorrection = false
        // Bawaannya mengabaikan teks kecil, sehingga screenshot layar penuh terbaca kosong.
        request.minimumTextHeightFraction = 0.002
        let size = CGSize(width: image.width, height: image.height)
        let lines = try await request.perform(on: image).compactMap { found -> RecognizedLine? in
            guard let text = found.topCandidates(1).first?.string else { return nil }
            let box = found.boundingBox.cgRect
            return RecognizedLine(text, CGRect(x: box.minX * size.width, y: (1 - box.maxY) * size.height, width: box.width * size.width, height: box.height * size.height))
        }
        return TextLayout.join(lines)
    }

    /// Clipboard hanya diganti jika ada teks.
    @MainActor static func copy(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        NSPasteboard.general.clearContents()
        return NSPasteboard.general.setString(text, forType: .string)
    }
}
