import AppKit

/// Space tersendiri di atas semua desktop, supaya isi notch diam di tempat saat user menggeser Space
/// atau masuk fullscreen. Dengan `.canJoinAllSpaces` saja, panel ikut terseret lalu muncul lagi belakangan.
///
/// Memakai fungsi window server yang tidak didokumentasikan. Jika hilang di macOS baru, panel kembali
/// ke perilaku `.canJoinAllSpaces`.
@MainActor
enum NotchSpace {
    private typealias Connection = @convention(c) () -> Int32
    private typealias Create = @convention(c) (Int32, Int32, CFDictionary?) -> UInt64
    private typealias SetLevel = @convention(c) (Int32, UInt64, Int32) -> Int32
    private typealias Show = @convention(c) (Int32, CFArray) -> Int32
    private typealias AddWindows = @convention(c) (Int32, CFArray, CFArray) -> Void

    /// Di atas desktop (0), tetapi jauh di bawah layar kunci (300) supaya screenshot tidak terlihat di sana.
    private static let level: Int32 = 1

    private static let add: ((Int) -> Void)? = {
        func find<T>(_ name: String, as type: T.Type) -> T? {
            dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: type) }
        }
        guard let connection = find("_CGSDefaultConnection", as: Connection.self), let create = find("CGSSpaceCreate", as: Create.self),
              let setLevel = find("CGSSpaceSetAbsoluteLevel", as: SetLevel.self), let show = find("CGSShowSpaces", as: Show.self),
              let addWindows = find("CGSAddWindowsToSpaces", as: AddWindows.self) else { return nil }
        // Space ini dilepas window server saat app berhenti.
        let id = connection(), space = create(id, 1, nil)
        guard space != 0 else { return nil }
        _ = setLevel(id, space, level)
        _ = show(id, [space] as CFArray)
        return { addWindows(id, [$0] as CFArray, [space] as CFArray) }
    }()

    /// Panggil setiap kali window ditampilkan.
    static func join(_ window: NSWindow) {
        guard window.windowNumber > 0 else { return }
        add?(window.windowNumber)
    }
}
