import CoreMedia
import ScreenCaptureKit
import SnapCore

/// Satu sesi scrolling capture: frame dari SCStream langsung disambung di antrean sendiri.
final class ScrollSession: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    enum Event: Sendable {
        case progress(rows: Int, isLost: Bool)
        case full
        case interrupted(Error)
    }
    struct Outcome: Sendable {
        let image: CapturedImage?
        /// Frame terakhir tidak tersambung.
        let isLost: Bool
    }

    let events: AsyncStream<Event>
    private let sink: AsyncStream<Event>.Continuation
    private let queue = DispatchQueue(label: "SnapCraft.scroll", qos: .userInitiated)
    private static let colorSpace = CGColorSpace(name: CGColorSpace.displayP3)!
    // Hanya disentuh dari start() dan finish(), yang dipanggil berurutan oleh ScrollController.
    private var stream: SCStream?
    // Hanya disentuh dari `queue`.
    private var stitcher: Stitcher?
    private var scale: CGFloat = 2
    private var isClosed = false

    override init() {
        (events, sink) = AsyncStream.makeStream()
        super.init()
    }

    func start(_ target: CaptureTarget) async throws {
        let source = try await ScreenCapturer.source(for: target)
        let config = SCStreamConfiguration()
        (config.width, config.height) = Geometry.pixelSize(source.size, scale: source.scale)
        if let rect = source.rect { config.sourceRect = rect }
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.colorSpaceName = CGColorSpace.displayP3
        config.showsCursor = false
        config.captureResolution = .best
        config.ignoreShadowsSingleWindow = true
        config.queueDepth = 6
        let scale = source.scale
        queue.sync { self.scale = scale }
        let stream = SCStream(filter: source.filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        self.stream = stream
        try await stream.startCapture()
    }

    func stop() async {
        // Error berarti stream sudah berhenti sendiri; frame yang ada tetap dipakai.
        do { try await stream?.stopCapture() } catch { NSLog("SnapCraft: stopCapture scroll: \(error)") }
        stream = nil
        sink.finish()
    }

    /// Hentikan, lalu ubah hasilnya menjadi PNG.
    func finish() async throws -> Outcome {
        await stop()
        return try await withCheckedThrowingContinuation { done in
            queue.async {
                self.isClosed = true
                let isLost = self.stitcher?.isLost ?? false
                let image = self.stitcher?.makeImage(colorSpace: Self.colorSpace)
                self.stitcher = nil
                done.resume(with: Result {
                    Outcome(image: try image.map { CapturedImage(png: try ScreenCapturer.encode($0, scale: self.scale), width: $0.width, height: $0.height) }, isLost: isLost)
                })
            }
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, !isClosed, let buffer = sampleBuffer.imageBuffer,
              let info = (CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]])?.first,
              let raw = info[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete else { return }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return }
        if stitcher == nil { stitcher = Stitcher(width: width, height: height) }
        guard let stitcher, stitcher.width == width, stitcher.height == height else { return }
        let step = stitcher.add(base, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer))
        if step == .full {
            isClosed = true
            sink.yield(.full)
        } else {
            sink.yield(.progress(rows: stitcher.rows, isLost: stitcher.isLost))
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: any Error) { sink.yield(.interrupted(error)) }
}
