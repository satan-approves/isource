import Foundation

enum Formatters {
    /// Human byte size, e.g. "1.2 GB". Decimal-free for plain bytes.
    static func bytes(_ value: Double) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var v = max(0, value)
        var i = 0
        while v >= 1024 && i < units.count - 1 { v /= 1024; i += 1 }
        return i == 0 ? String(format: "%.0f %@", v, units[i])
                      : String(format: "%.1f %@", v, units[i])
    }

    /// Compact rate for the menu bar, e.g. "1.2M" (bytes/sec, unit suffix only).
    static func speedShort(_ bytesPerSec: Double) -> String {
        let units = ["B", "K", "M", "G", "T"]
        var v = max(0, bytesPerSec)
        var i = 0
        while v >= 1024 && i < units.count - 1 { v /= 1024; i += 1 }
        return i == 0 ? String(format: "%.0f%@", v, units[i])
                      : String(format: "%.1f%@", v, units[i])
    }

    /// Percent from a 0...1 fraction, e.g. 0.734 -> "73%".
    static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }
}
