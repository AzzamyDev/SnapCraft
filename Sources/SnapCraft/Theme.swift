import AppKit
import SwiftUI

enum Theme {
    static let accent = NSColor(srgbRed: 1, green: 0xB2 / 255, blue: 0x24 / 255, alpha: 1)
    static let onAccent = NSColor(srgbRed: 0x17 / 255, green: 0x19 / 255, blue: 0x1C / 255, alpha: 1)
    static let recording = NSColor(srgbRed: 1, green: 0.27, blue: 0.23, alpha: 1)
    static let settingsGreen = NSColor(srgbRed: 0x2F / 255, green: 0x5D / 255, blue: 0x62 / 255, alpha: 1)
}

@MainActor
enum ErrorAlert {
    static func show(_ title: String, _ message: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}
