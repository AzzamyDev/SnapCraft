import AppKit
import CoreGraphics
import ServiceManagement
import SnapCore

@MainActor
enum ScreenPermission {
    static var isGranted: Bool { CGPreflightScreenCaptureAccess() }
    static func request() { _ = CGRequestScreenCaptureAccess() }
}

@MainActor
enum SystemSettingsLink {
    static func openScreenRecording() { open("com.apple.preference.security?Privacy_ScreenCapture") }
    static func openKeyboardShortcuts() { open("com.apple.Keyboard-Settings.extension?Shortcuts") }

    private static func open(_ path: String) {
        guard let url = URL(string: "x-apple.systempreferences:" + path), NSWorkspace.shared.open(url) else {
            ErrorAlert.show(L("System Settings tidak bisa dibuka"), L("Buka System Settings secara manual dari menu Apple."))
            return
        }
    }
}

enum BuiltInShortcuts {
    /// Hanya membaca. App tidak pernah mengubah pintasan sistem.
    static var stillEnabled: Bool {
        let domain = "com.apple.symbolichotkeys" as CFString
        CFPreferencesAppSynchronize(domain)
        return SystemShortcuts.builtInStillEnabled(CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, domain) as? [String: Any])
    }
}

@MainActor
enum AppRelauncher {
    /// Izin rekam layar baru berlaku setelah app dibuka ulang.
    static func relaunch() {
        let task = Process()
        task.executableURL = URL(filePath: "/bin/sh")
        task.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; open \"$2\"", "sh",
                          String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath]
        do { try task.run(); NSApp.terminate(nil) } catch {
            ErrorAlert.show(L("Tidak bisa membuka ulang"), L("Tutup lalu buka SnapCraft secara manual.\n\n\(error.localizedDescription)"))
        }
    }
}
