import Foundation

/// What the SSD menu-bar item displays.
enum DiskDisplayMode: String, CaseIterable {
    case capacity   // used capacity %
    case activity   // live read/write throughput
}

/// Persisted user preferences (UserDefaults). Per-module menu-bar visibility and
/// the SSD display mode; grows as later phases add interval/weight settings.
final class Settings {
    static let shared = Settings()
    private let defaults = UserDefaults.standard

    private func enabledKey(_ id: String) -> String { "module.\(id).enabled" }

    /// Whether a module's menu-bar item is shown. Defaults to true.
    func isEnabled(_ id: String) -> Bool {
        defaults.object(forKey: enabledKey(id)) as? Bool ?? true
    }

    func setEnabled(_ on: Bool, for id: String) {
        defaults.set(on, forKey: enabledKey(id))
    }

    func diskDisplayMode() -> DiskDisplayMode {
        DiskDisplayMode(rawValue: defaults.string(forKey: "disk.displayMode") ?? "") ?? .capacity
    }

    func setDiskDisplayMode(_ mode: DiskDisplayMode) {
        defaults.set(mode.rawValue, forKey: "disk.displayMode")
    }
}
