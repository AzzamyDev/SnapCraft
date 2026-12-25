import CoreGraphics

/// Koordinat overlay dan ScreenCaptureKit sama-sama memakai titik (0,0) di kiri atas.
public enum Geometry {
    /// Kotak dari dua titik drag, ke arah mana pun, dibatasi tepi layar.
    public static func selection(from a: CGPoint, to b: CGPoint, in bounds: CGRect) -> CGRect {
        let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
        let clipped = rect.intersection(bounds)
        return clipped.isNull ? .zero : clipped
    }

    /// Rapatkan ke batas piksel supaya hasil tidak buram.
    public static func pixelAligned(_ rect: CGRect, scale: CGFloat) -> CGRect {
        let x = (rect.minX * scale).rounded(), y = (rect.minY * scale).rounded()
        let maxX = (rect.maxX * scale).rounded(), maxY = (rect.maxY * scale).rounded()
        return CGRect(x: x / scale, y: y / scale, width: (maxX - x) / scale, height: (maxY - y) / scale)
    }

    public static func pixelSize(_ size: CGSize, scale: CGFloat) -> (width: Int, height: Int) {
        (max(1, Int((size.width * scale).rounded())), max(1, Int((size.height * scale).rounded())))
    }

    /// Koordinat global Core Graphics menjadi koordinat lokal satu layar.
    public static func local(_ global: CGRect, display: CGRect) -> CGRect {
        global.offsetBy(dx: -display.minX, dy: -display.minY)
    }
}
