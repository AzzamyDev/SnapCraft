import AppKit
import SnapCore

/// Menjalankan PaddleOCR di proses terpisah: app ini sendiri dengan argumen `--ocr`.
/// ONNX Runtime menahan sampai 2 GB setelah dipakai; dengan proses terpisah semuanya kembali begitu selesai,
/// dan OCR yang macet atau crash tidak ikut menjatuhkan app.
enum OCRHelper {
    static let argument = "--ocr"

    /// Dipanggil paling awal di main. Gambar dari stdin, teks ke stdout.
    static func runIfRequested() {
        guard CommandLine.arguments.dropFirst().first == argument else { return }
        do {
            guard let engine = PaddleOCR.bundled else { throw PaddleOCR.Failure(L("Model teks tidak ada di dalam app. Pasang ulang SnapCraft.")) }
            let data = try FileHandle.standardInput.readToEnd() ?? Data()
            guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw PaddleOCR.Failure(L("Gambar tidak bisa dibaca."))
            }
            let text = TextLayout.join(TextLayout.readingOrder(try engine.recognize(image)))
            try FileHandle.standardOutput.write(contentsOf: Data(text.utf8))
            exit(0)
        } catch {
            try? FileHandle.standardError.write(contentsOf: Data(error.localizedDescription.utf8))
            exit(1)
        }
    }

    /// Memblokir sampai selesai; panggil di luar main thread.
    static func recognize(_ image: Data, executable: URL, timeout: Double = 30) throws -> String {
        let process = Process(), input = Pipe(), output = Pipe(), errors = Pipe()
        process.executableURL = executable
        process.arguments = [argument]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errors
        process.qualityOfService = .userInitiated
        // Jika proses bantu mati duluan, tulisan harus gagal biasa, bukan mematikan app lewat SIGPIPE.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        try process.run()
        let watchdog = DispatchWorkItem { process.interrupt(); kill(process.processIdentifier, SIGKILL) }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
        defer { watchdog.cancel() }

        try? input.fileHandleForWriting.write(contentsOf: image)
        try? input.fileHandleForWriting.close()
        let text = try output.fileHandleForReading.readToEnd() ?? Data()
        let message = try errors.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            throw PaddleOCR.Failure(message.isEmpty ? L("Proses pembaca teks berhenti mendadak.") : String(decoding: message, as: UTF8.self))
        }
        return String(decoding: text, as: UTF8.self)
    }
}
