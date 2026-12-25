import AppKit

/// Suara screenshot bawaan macOS, mengikuti volume Mac.
@MainActor
enum ShutterSound {
    static let sound = NSSound(contentsOfFile: "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif", byReference: true)
        ?? NSSound(named: "Pop") // Cadangan jika lokasi file sistem berubah.

    static func play() {
        // Capture beruntun memutar ulang suara dari awal.
        sound?.stop()
        sound?.play()
    }
}
