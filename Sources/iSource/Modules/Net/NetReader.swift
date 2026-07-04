import Foundation
import Darwin
import SystemConfiguration

/// Network throughput on the primary interface (bytes/sec).
struct NetUsage: Equatable {
    var uploadBytesPerSec: Double = 0
    var downloadBytesPerSec: Double = 0
    var interfaceName: String = ""
}

/// Computes up/down rates from the delta of the primary interface's cumulative
/// byte counters (`if_data.ifi_obytes/ifi_ibytes`) between samples.
///
/// Mirrors exelban/stats' Net `UsageReader` interface path (MIT): pick the
/// primary interface, read its counters via `getifaddrs`, diff over the tick.
final class NetReader: MetricReader<NetUsage> {
    private var prevUp: Int64 = 0
    private var prevDown: Int64 = 0
    private var prevTime: Date?

    init() { super.init(interval: 1, label: "net") }

    override func read() {
        let iface = Self.primaryInterface()
        guard let counters = Self.byteCounters(for: iface) else {
            publish(NetUsage(interfaceName: iface ?? ""))
            return
        }

        let now = Date()
        defer {
            prevUp = counters.up
            prevDown = counters.down
            prevTime = now
        }

        guard let last = prevTime else {
            // First sample: establish a baseline, report zero.
            publish(NetUsage(interfaceName: iface ?? ""))
            return
        }
        let dt = now.timeIntervalSince(last)
        guard dt > 0 else { return }

        // Counters reset on interface change; clamp negative deltas to zero.
        let up = max(0, counters.up - prevUp)
        let down = max(0, counters.down - prevDown)
        publish(NetUsage(
            uploadBytesPerSec: Double(up) / dt,
            downloadBytesPerSec: Double(down) / dt,
            interfaceName: iface ?? ""
        ))
    }

    /// The system's primary IPv4 interface (e.g. "en0"), or nil if offline.
    private static func primaryInterface() -> String? {
        guard let store = SCDynamicStoreCreate(nil, "iSource.net" as CFString, nil, nil),
              let info = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString) as? [String: Any]
        else { return nil }
        return info["PrimaryInterface"] as? String
    }

    /// Sum AF_LINK byte counters for the named interface; if `ifaceName` is nil
    /// (offline / unknown), fall back to summing physical `en*` / cellular links.
    private static func byteCounters(for ifaceName: String?) -> (up: Int64, down: Int64)? {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0 else { return nil }
        defer { freeifaddrs(addrs) }

        var up: Int64 = 0
        var down: Int64 = 0
        var found = false

        var p = addrs
        while let cur = p {
            defer { p = cur.pointee.ifa_next }
            let name = String(cString: cur.pointee.ifa_name)

            let matches: Bool
            if let ifaceName {
                matches = (name == ifaceName)
            } else {
                matches = name.hasPrefix("en") || name.hasPrefix("pdp_ip")
            }
            guard matches else { continue }

            guard let addr = cur.pointee.ifa_addr,
                  addr.pointee.sa_family == UInt8(AF_LINK),
                  let data = cur.pointee.ifa_data else { continue }

            let ifData = data.assumingMemoryBound(to: if_data.self).pointee
            up += Int64(ifData.ifi_obytes)
            down += Int64(ifData.ifi_ibytes)
            found = true
        }
        return found ? (up, down) : nil
    }
}
