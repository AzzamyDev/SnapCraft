import AVFoundation
import ScreenCaptureKit
import SnapCore

/// Satu sesi SCStream yang menulis langsung ke file. Callback datang dari thread lain, diteruskan lewat `events`.
final class RecorderSession: NSObject, SCStreamDelegate, SCRecordingOutputDelegate, @unchecked Sendable {
    enum Event: Sendable { case started, finished, failed(Error), interrupted(Error) }

    let events: AsyncStream<Event>
    private let sink: AsyncStream<Event>.Continuation
    // Hanya disentuh dari start() dan stop(), yang dipanggil berurutan oleh RecordingController.
    private var stream: SCStream?
    private var output: SCRecordingOutput?

    override init() {
        (events, sink) = AsyncStream.makeStream()
        super.init()
    }

    /// `fixed` dipakai bagian setelah jeda: ukurannya harus sama dengan bagian pertama supaya bisa disambung.
    @discardableResult
    func start(_ target: CaptureTarget, to url: URL, fps: Int, showsCursor: Bool, format fixed: VideoFormat? = nil) async throws -> VideoFormat {
        let source = try await ScreenCapturer.source(for: target)
        let format = fixed ?? VideoFormat(source.size, scale: source.scale)
        let config = SCStreamConfiguration()
        config.width = format.width
        config.height = format.height
        config.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(fps))
        config.showsCursor = showsCursor
        config.captureResolution = .best
        config.capturesAudio = false
        config.ignoreShadowsSingleWindow = true
        config.queueDepth = 6
        if let rect = source.rect { config.sourceRect = CGRect(origin: rect.origin, size: format.points) }

        let recording = SCRecordingOutputConfiguration()
        recording.outputURL = url
        recording.outputFileType = .mp4
        recording.videoCodecType = format.needsHEVC && recording.availableVideoCodecTypes.contains(.hevc) ? .hevc : .h264

        let stream = SCStream(filter: source.filter, configuration: config, delegate: self)
        let output = SCRecordingOutput(configuration: recording, delegate: self)
        // Dipasang sebelum mulai supaya frame pertama ikut terekam.
        try stream.addRecordingOutput(output)
        self.stream = stream
        self.output = output
        try await stream.startCapture()
        return format
    }

    func stop() async throws { try await stream?.stopCapture() }

    /// Tutup aliran jika sistem tidak pernah memberi tanda selesai.
    func giveUp() { sink.finish() }

    func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) { sink.yield(.started) }
    func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) { sink.yield(.finished) }
    func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: any Error) { sink.yield(.failed(error)) }
    func stream(_ stream: SCStream, didStopWithError error: any Error) { sink.yield(.interrupted(error)) }
}
