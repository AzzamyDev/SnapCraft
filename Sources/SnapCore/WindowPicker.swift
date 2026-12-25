import CoreGraphics

public struct WindowInfo: Equatable, Sendable {
    public let id: UInt32
    /// Koordinat global Core Graphics.
    public let frame: CGRect
    public let app: String
    public let pid: Int32
    public let layer: Int
    public let alpha: Double

    public init(id: UInt32, frame: CGRect, app: String, pid: Int32, layer: Int, alpha: Double) {
        self.id = id; self.frame = frame; self.app = app; self.pid = pid; self.layer = layer; self.alpha = alpha
    }
}

public enum WindowPicker {
    /// Buang window app sendiri, Dock, menu bar, dan window kecil atau tak terlihat. Urutan dipertahankan.
    public static func selectable(_ windows: [WindowInfo], excludingPID pid: Int32) -> [WindowInfo] {
        windows.filter {
            $0.pid != pid && (0..<20).contains($0.layer) && $0.alpha > 0.01
                && $0.frame.width >= 40 && $0.frame.height >= 40
        }
    }

    /// Daftar harus terurut dari paling depan.
    public static func topmost(at point: CGPoint, in windows: [WindowInfo]) -> WindowInfo? {
        windows.first { $0.frame.contains(point) }
    }
}
