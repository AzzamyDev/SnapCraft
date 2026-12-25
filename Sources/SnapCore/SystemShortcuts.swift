import Foundation

public enum SystemShortcuts {
    /// ID pintasan macOS: 28 = ⇧⌘3, 30 = ⇧⌘4, 184 = ⇧⌘5. Entri yang tidak ada berarti masih aktif.
    public static func builtInStillEnabled(_ keys: [String: Any]?) -> Bool {
        ["28", "30", "184"].contains { id in
            guard let entry = keys?[id] as? [String: Any], let on = entry["enabled"] as? NSNumber else { return true }
            return on.boolValue
        }
    }
}
