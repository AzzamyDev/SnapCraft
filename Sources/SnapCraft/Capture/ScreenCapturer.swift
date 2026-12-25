import AppKit
import ImageIO
import ScreenCaptureKit
import SnapCore
import UniformTypeIdentifiers

enum CaptureTarget: Sendable {
    /// rect nil berarti seluruh layar. Koordinat lokal layar, (0,0) di kiri atas.
    case display(CGDirectDisplayID, rect: CGRect?)
    case window(CGWindowID)
}

struct CapturedImage: Sendable {
    let png: Data
    let width: Int
    let height: Int
}

enum CaptureError: LocalizedError {
    case displayGone, windowGone, encodingFailed
    var errorDescription: String? {
        switch self {
        case .displayGone: return L("Layar tidak ditemukan. Mungkin baru saja dilepas.")
        case .windowGone: return L("Window sudah tertutup sebelum sempat diambil.")
        case .encodingFailed: return L("Gambar gagal diubah menjadi PNG.")
        }
    }
}

enum ScreenCapturer {
    struct Source {
        let filter: SCContentFilter
        /// Bagian layar yang diambil, nil berarti seluruh filter.
        let rect: CGRect?
        let size: CGSize
        var scale: CGFloat { CGFloat(filter.pointPixelScale) }
    }

    /// Dipakai screenshot dan rekaman.
    static func source(for target: CaptureTarget) async throws -> Source {
        // Window di luar layar ikut didaftar supaya app ini selalu ketemu dan bisa dikecualikan.
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        switch target {
        case .display(let id, let rect):
            guard let display = content.displays.first(where: { $0.displayID == id }) else { throw CaptureError.displayGone }
            let own = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
            let filter = SCContentFilter(display: display, excludingApplications: own, exceptingWindows: [])
            return Source(filter: filter, rect: rect, size: rect?.size ?? filter.contentRect.size)
        case .window(let id):
            guard let window = content.windows.first(where: { $0.windowID == id }) else { throw CaptureError.windowGone }
            let filter = SCContentFilter(desktopIndependentWindow: window)
            return Source(filter: filter, rect: nil, size: filter.contentRect.size)
        }
    }

    static func capture(_ target: CaptureTarget) async throws -> CapturedImage {
        let source = try await source(for: target)
        let config = SCStreamConfiguration()
        config.showsCursor = false
        config.captureResolution = .best
        config.ignoreShadowsSingleWindow = true
        if let rect = source.rect { config.sourceRect = rect }
        (config.width, config.height) = Geometry.pixelSize(source.size, scale: source.scale)

        let image = try await SCScreenshotManager.captureImage(contentFilter: source.filter, configuration: config)
        return CapturedImage(png: try encode(image, scale: source.scale), width: image.width, height: image.height)
    }

    /// DPI ikut ditulis supaya gambar Retina tampil dengan ukuran aslinya.
    static func encode(_ image: CGImage, scale: CGFloat) throws -> Data {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { throw CaptureError.encodingFailed }
        let dpi = 72 * scale
        CGImageDestinationAddImage(dest, image, [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw CaptureError.encodingFailed }
        return data as Data
    }
}

enum WindowList {
    /// Terurut dari paling depan. Hanya metadata, bukan API gambar lama.
    static func current() -> [WindowInfo] {
        let raw = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let all = raw.compactMap { w -> WindowInfo? in
            guard let id = w[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = w[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return WindowInfo(id: id, frame: frame, app: w[kCGWindowOwnerName as String] as? String ?? "",
                              pid: w[kCGWindowOwnerPID as String] as? Int32 ?? 0,
                              layer: w[kCGWindowLayer as String] as? Int ?? 0,
                              alpha: w[kCGWindowAlpha as String] as? Double ?? 1)
        }
        return WindowPicker.selectable(all, excludingPID: ProcessInfo.processInfo.processIdentifier)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? CGMainDisplayID()
    }

    static var underMouse: NSScreen? {
        screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? main ?? screens.first
    }
}
