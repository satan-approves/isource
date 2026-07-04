import Foundation
import IOKit

/// System-wide GPU utilization from the IOAccelerator PerformanceStatistics.
/// Per-process GPU isn't available on macOS, so this is the only GPU signal —
/// used by both the GPU menu-bar module and the Processes view header.
enum SystemGPU {
    /// Max utilization (0...1) across all GPUs, or nil if none report it.
    static func utilization() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault,
                                           IOServiceMatching("IOAccelerator"),
                                           &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var maxUtil: Double? = nil
        var service = IOIteratorNext(iterator)
        while service != 0 {
            var props: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dict = props?.takeRetainedValue() as? [String: Any],
               let stats = dict["PerformanceStatistics"] as? [String: Any],
               let raw = (stats["Device Utilization %"] as? Int) ?? (stats["GPU Activity(%)"] as? Int) {
                maxUtil = max(maxUtil ?? 0, min(100.0, Double(raw)) / 100.0)
            }
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }
        return maxUtil
    }
}
