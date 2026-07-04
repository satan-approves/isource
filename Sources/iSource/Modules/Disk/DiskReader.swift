import Foundation
import Darwin
import IOKit

/// Boot-volume capacity (bytes) plus aggregate live disk I/O (bytes/sec).
struct DiskUsage: Equatable {
    var total: Int64 = 0
    var free: Int64 = 0
    var used: Int64 = 0
    var volumeName: String = ""
    var readBytesPerSec: Double = 0
    var writeBytesPerSec: Double = 0

    var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

/// Reads boot-volume ("/") capacity via `statfs`, and total disk throughput by
/// diffing the cumulative byte counters of every `IOBlockStorageDriver`.
///
/// The capacity path mirrors stats' `CapacityReader`; the activity path is the
/// core of stats' `ActivityReader` (MIT) — its "Statistics" → "Bytes (Read/Write)"
/// — but summed straight from the IORegistry instead of via DiskArbitration.
final class DiskReader: MetricReader<DiskUsage> {
    private var volumeName = "Macintosh HD"
    private var prevRead: Int64 = 0
    private var prevWrite: Int64 = 0
    private var prevTime: Date?

    init() { super.init(interval: 1, label: "disk") }

    override func setup() {
        let url = URL(fileURLWithPath: "/")
        if let values = try? url.resourceValues(forKeys: [.volumeNameKey]),
           let name = values.volumeName {
            volumeName = name
        }
    }

    override func read() {
        var u = DiskUsage()
        u.volumeName = volumeName

        // Capacity
        var stat = statfs()
        if statfs("/", &stat) == 0 {
            let blockSize = Int64(stat.f_bsize)
            u.total = Int64(stat.f_blocks) * blockSize
            u.free = Int64(stat.f_bfree) * blockSize
            u.used = max(0, u.total - u.free)
        }

        // Activity (delta of cumulative bytes across all block-storage drivers)
        if let io = Self.totalBlockStorageBytes() {
            let now = Date()
            if let last = prevTime {
                let dt = now.timeIntervalSince(last)
                if dt > 0 {
                    u.readBytesPerSec = Double(max(0, io.read - prevRead)) / dt
                    u.writeBytesPerSec = Double(max(0, io.write - prevWrite)) / dt
                }
            }
            prevRead = io.read
            prevWrite = io.write
            prevTime = now
        }

        publish(u)
    }

    /// Sum `Bytes (Read)` / `Bytes (Write)` across every IOBlockStorageDriver.
    private static func totalBlockStorageBytes() -> (read: Int64, write: Int64)? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault,
                                           IOServiceMatching("IOBlockStorageDriver"),
                                           &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var read: Int64 = 0
        var write: Int64 = 0
        var found = false

        var service = IOIteratorNext(iterator)
        while service != 0 {
            var props: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dict = props?.takeRetainedValue() as? [String: Any],
               let stats = dict["Statistics"] as? [String: Any] {
                read += (stats["Bytes (Read)"] as? Int64) ?? 0
                write += (stats["Bytes (Write)"] as? Int64) ?? 0
                found = true
            }
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }
        return found ? (read, write) : nil
    }
}
