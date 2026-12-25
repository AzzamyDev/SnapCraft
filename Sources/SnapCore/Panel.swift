import CoreGraphics
import Foundation

public enum PanelRetention: String, Codable, CaseIterable, Sendable {
    case forever, hour, tenSeconds
    public var seconds: TimeInterval? {
        switch self {
        case .forever: return nil
        case .hour: return 3600
        case .tenSeconds: return 10
        }
    }
}

public enum ShotAge {
    public static func text(from date: Date, now: Date) -> String {
        let s = Int(now.timeIntervalSince(date))
        switch s {
        case ..<60: return L("baru saja")
        case ..<3600: return L("\(s / 60) menit lalu")
        case ..<86_400: return L("\(s / 3600) jam lalu")
        default: return L("\(s / 86_400) hari lalu")
        }
    }
}

/// Posisi panel dalam koordinat AppKit (kiri bawah). Ukuran notch selalu dari sistem.
public struct NotchLayout: Equatable, Sendable {
    public let hasNotch: Bool
    public let notchWidth: CGFloat
    /// Tinggi baris judul, sejajar dengan notch.
    public let headerHeight: CGFloat
    private let centerX: CGFloat
    private let top: CGFloat

    public init(screen: CGRect, menuBarHeight: CGFloat, safeTop: CGFloat, left: CGRect?, right: CGRect?) {
        if safeTop > 0, let left, let right, right.minX > left.maxX {
            hasNotch = true
            notchWidth = right.minX - left.maxX
            headerHeight = max(32, safeTop)
            centerX = (left.maxX + right.minX) / 2
            top = screen.maxY
        } else {
            hasNotch = false
            notchWidth = 0
            headerHeight = 32
            centerX = screen.midX
            top = screen.maxY - menuBarHeight - 6
        }
    }

    /// Sisi kiri dan kanan notch selalu punya ruang untuk isi.
    public func size(open: Bool) -> CGSize {
        open ? CGSize(width: max(490, notchWidth + 240), height: headerHeight + 140)
            : CGSize(width: max(300, notchWidth + 120), height: hasNotch ? headerHeight + 4 : 36)
    }

    public func frame(open: Bool) -> CGRect {
        frame(size(open: open))
    }

    /// Kontrol rekaman: durasi di kiri notch, tombol di kanan. Tanpa notch jadi kapsul dengan tombol berlabel.
    public var recordingFrame: CGRect {
        frame(hasNotch ? CGSize(width: notchWidth + 184, height: headerHeight + 4) : CGSize(width: 290, height: 44))
    }

    public static let hintHeight: CGFloat = 24
    /// Kontrol scrolling capture: sama seperti rekaman, ditambah satu baris petunjuk di bawahnya.
    public var scrollFrame: CGRect {
        frame(CGSize(width: max(340, notchWidth + 200), height: (hasNotch ? headerHeight + 4 : 40) + Self.hintHeight))
    }

    public static let toastHeight: CGFloat = 48
    /// Pemberitahuan singkat, isinya di bawah area fisik notch. Tidak lebih sempit dari kontrol rekaman.
    public var toastFrame: CGRect {
        frame(CGSize(width: max(340, notchWidth + 184), height: (hasNotch ? headerHeight : 0) + Self.toastHeight))
    }

    private func frame(_ s: CGSize) -> CGRect {
        CGRect(x: (centerX - s.width / 2).rounded(), y: top - s.height, width: s.width, height: s.height)
    }
}

/// Ukuran dan posisi preview besar. Koordinat AppKit: y ke atas.
public enum PreviewLayout {
    /// Hasil scroll yang panjang: ditampilkan selebar aslinya dan digeser, karena jika dimuat utuh jadi terlalu kecil.
    public static func isTall(_ pixels: CGSize) -> Bool { pixels.height > pixels.width * 2.5 && pixels.height > 1600 }

    /// Ukuran asli jika muat, diperkecil jika tidak, di tengah ruang di bawah panel hasil.
    public static func frame(_ pixels: CGSize, scale: CGFloat, visible: CGRect, below limit: CGFloat) -> CGRect {
        let top = min(visible.maxY, limit) - 16
        let room = CGRect(x: visible.minX + 24, y: visible.minY + 16, width: visible.width - 48, height: max(120, top - visible.minY - 16))
        let size = CGSize(width: max(1, pixels.width / scale), height: max(1, pixels.height / scale))
        let fit = min(1, room.width / size.width, isTall(pixels) ? 1 : room.height / size.height)
        let width = min(room.width, max(240, size.width * fit)).rounded(), height = min(room.height, max(160, size.height * fit)).rounded()
        return CGRect(x: (room.midX - width / 2).rounded(), y: (room.midY - height / 2).rounded(), width: width, height: height)
    }
}
