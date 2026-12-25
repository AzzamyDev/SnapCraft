// Membuat Resources/AppIcon.icns. Jalankan: swift scripts/make-icon.swift
import AppKit

func color(_ hex: Int) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func draw(_ pixels: Int) -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)

    // Kisi ikon macOS: kotak 824 di kanvas 1024.
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
    c.saveGState()
    c.addPath(tile); c.clip()
    // Navy gelap dengan cahaya biru di tengah, sama seperti ikon ZReq.
    c.drawLinearGradient(CGGradient(colorsSpace: space, colors: [color(0x111B2D), color(0x0B1423)] as CFArray, locations: [0, 1])!,
                         start: CGPoint(x: 100, y: 924), end: CGPoint(x: 924, y: 100), options: [])
    let glow = [0.75, 0.35, 0].map { color(0x1F4480).copy(alpha: $0)! }
    c.drawRadialGradient(CGGradient(colorsSpace: space, colors: glow as CFArray, locations: [0, 0.5, 1])!,
                         startCenter: CGPoint(x: 512, y: 512), startRadius: 0, endCenter: CGPoint(x: 512, y: 512), endRadius: 340, options: [])
    c.restoreGState()

    let line: CGFloat = 46
    let near: CGFloat = 290, far: CGFloat = 1024 - near, arm: CGFloat = 130, radius: CGFloat = 70
    c.setStrokeColor(color(0xFFB224)); c.setLineWidth(line); c.setLineCap(.round)
    for (x, y) in [(near, near), (near, far), (far, near), (far, far)] {
        let dx: CGFloat = x == near ? 1 : -1, dy: CGFloat = y == near ? 1 : -1
        c.move(to: CGPoint(x: x, y: y + dy * arm))
        c.addArc(tangent1End: CGPoint(x: x, y: y), tangent2End: CGPoint(x: x + dx * arm, y: y), radius: radius)
        c.addLine(to: CGPoint(x: x + dx * arm, y: y))
        c.strokePath()
    }
    let dot: CGFloat = 66
    c.setFillColor(color(0xFFFFFF)); c.fillEllipse(in: CGRect(x: 512 - dot, y: 512 - dot, width: dot * 2, height: dot * 2))
    return c.makeImage()!
}

let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let set = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
// Tanpa 16 dan 32: di ukuran itu macOS tidak mengenali bentuknya dan menambah bingkai abu-abu.
for points in [128, 256, 512] {
    for scale in [1, 2] {
        let png = NSBitmapImageRep(cgImage: draw(points * scale)).representation(using: .png, properties: [:])!
        try png.write(to: set.appending(path: "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
    }
}
let tool = try Process.run(URL(filePath: "/usr/bin/iconutil"), arguments: ["-c", "icns", set.path, "-o", root.appending(path: "Resources/AppIcon.icns").path])
tool.waitUntilExit()
try FileManager.default.removeItem(at: set)
exit(tool.terminationStatus)
