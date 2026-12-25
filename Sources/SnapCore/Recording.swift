import CoreGraphics
import Foundation

/// Ukuran video yang diterima encoder: selalu genap, dan HEVC untuk layar yang terlalu besar bagi H.264.
public struct VideoFormat: Equatable, Sendable {
    public let width: Int
    public let height: Int
    /// Ukuran area dalam titik setelah dibulatkan, supaya gambar tidak ikut ditarik.
    public let points: CGSize
    public var needsHEVC: Bool { max(width, height) > 4096 || min(width, height) > 2304 }

    public init(_ size: CGSize, scale: CGFloat) {
        width = max(2, Int((size.width * scale).rounded(.down)) / 2 * 2)
        height = max(2, Int((size.height * scale).rounded(.down)) / 2 * 2)
        points = CGSize(width: CGFloat(width) / scale, height: CGFloat(height) / scale)
    }
}

public enum Clock {
    public static func text(_ seconds: Double) -> String {
        let s = max(0, Int(seconds))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}
