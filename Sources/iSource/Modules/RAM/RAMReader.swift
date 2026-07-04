import Foundation
import Darwin

/// Memory usage snapshot (bytes). `used` mirrors Activity Monitor's accounting.
struct RAMUsage: Equatable {
    var total: Double = 0
    var used: Double = 0
    var free: Double = 0
    var app: Double = 0
    var wired: Double = 0
    var compressed: Double = 0

    var usedFraction: Double { total > 0 ? used / total : 0 }
}

/// Reads memory stats via `host_statistics64(HOST_VM_INFO64)`; total physical
/// memory comes from `hw.memsize` (64-bit; avoids the 32-bit `max_mem` cap).
///
/// Ported from exelban/stats `Modules/RAM/readers.swift` (`UsageReader`, MIT),
/// minus the swap/pressure detail (added later in the popup).
final class RAMReader: MetricReader<RAMUsage> {
    private var totalSize: Double = 0

    init() { super.init(interval: 1, label: "ram") }

    override func setup() {
        var size: UInt64 = 0
        var len = MemoryLayout<UInt64>.size
        if sysctlbyname("hw.memsize", &size, &len, nil, 0) == 0 {
            totalSize = Double(size)
        }
    }

    override func read() {
        var stats = vm_statistics64()
        var count = UInt32(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS, totalSize > 0 else { return }

        let page = Double(vm_page_size)
        let active = Double(stats.active_count) * page
        let speculative = Double(stats.speculative_count) * page
        let inactive = Double(stats.inactive_count) * page
        let wired = Double(stats.wire_count) * page
        let compressed = Double(stats.compressor_page_count) * page
        let purgeable = Double(stats.purgeable_count) * page
        let external = Double(stats.external_page_count) * page

        let used = active + inactive + speculative + wired + compressed - purgeable - external

        var u = RAMUsage()
        u.total = totalSize
        u.used = max(0, used)
        u.free = totalSize - u.used
        u.wired = wired
        u.compressed = compressed
        u.app = max(0, used - wired - compressed)
        publish(u)
    }
}
