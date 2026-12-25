import Carbon.HIToolbox
import SnapCore

/// Hotkey global lewat Carbon, tanpa izin Accessibility.
@MainActor
final class HotKeyCenter {
    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private let onPress: (HotKeyAction) -> Void
    private static let signature: OSType = 0x534E_4350 // "SNCP"

    /// Instance harus hidup selama app berjalan, karena handler menyimpan pointernya.
    init(onPress: @escaping (HotKeyAction) -> Void) {
        self.onPress = onPress
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr, let context else { return status }
            let index = Int(id.id), center = UInt(bitPattern: context)
            // Event Carbon selalu datang di main thread.
            MainActor.assumeIsolated {
                guard HotKeyAction.allCases.indices.contains(index), let pointer = UnsafeRawPointer(bitPattern: center) else { return }
                Unmanaged<HotKeyCenter>.fromOpaque(pointer).takeUnretainedValue().onPress(HotKeyAction.allCases[index])
            }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// Mengembalikan aksi yang gagal didaftarkan.
    func register(_ settings: HotKeySettings) -> Set<HotKeyAction> {
        unregister()
        var failed: Set<HotKeyAction> = []
        for (index, action) in HotKeyAction.allCases.enumerated() {
            let combo = settings[action]
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(combo.keyCode, combo.modifiers.rawValue, EventHotKeyID(signature: Self.signature, id: UInt32(index)),
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { refs.append(ref) } else { failed.insert(action) }
        }
        return failed
    }

    func unregister() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
    }
}
