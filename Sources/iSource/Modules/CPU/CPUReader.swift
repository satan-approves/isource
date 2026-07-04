import Foundation
import Darwin

/// Aggregate CPU load sample. All fields are fractions in 0...1, normalized
/// across the whole machine (1.0 == every core fully busy).
struct CPULoad: Equatable {
    var totalUsage: Double = 0   // systemLoad + userLoad
    var systemLoad: Double = 0
    var userLoad: Double = 0     // includes "nice", as Activity Monitor does
    var idleLoad: Double = 0
}

/// Reads overall CPU utilization via `host_statistics(HOST_CPU_LOAD_INFO)`,
/// computing usage from the delta of cumulative CPU ticks between samples.
///
/// Ported from exelban/stats `Modules/CPU/readers.swift` (`LoadReader`, MIT),
/// reduced to the aggregate path and stripped of the SystemKit/Store/DB
/// dependencies. Per-core / P-vs-E breakdown is added later for the popup.
final class CPUReader: MetricReader<CPULoad> {
    private var previousInfo = host_cpu_load_info()

    init() { super.init(interval: 1, label: "cpu") }

    override func setup() {
        // Prime the baseline so the first computed delta (~50ms later) is small
        // rather than "average since boot".
        if let info = Self.hostCPULoadInfo() { previousInfo = info }
    }

    override func read() {
        guard let info = Self.hostCPULoadInfo() else { return }

        // cpu_ticks tuple order matches CPU_STATE_*: .0 user, .1 system, .2 idle, .3 nice
        let userDiff = Double(info.cpu_ticks.0 &- previousInfo.cpu_ticks.0)
        let sysDiff  = Double(info.cpu_ticks.1 &- previousInfo.cpu_ticks.1)
        let idleDiff = Double(info.cpu_ticks.2 &- previousInfo.cpu_ticks.2)
        let niceDiff = Double(info.cpu_ticks.3 &- previousInfo.cpu_ticks.3)
        previousInfo = info

        let total = userDiff + sysDiff + idleDiff + niceDiff
        guard total > 0 else { return }

        var load = CPULoad()
        load.systemLoad = sysDiff / total
        load.userLoad = (userDiff + niceDiff) / total
        load.idleLoad = idleDiff / total
        load.totalUsage = load.systemLoad + load.userLoad
        publish(load)
    }

    private static func hostCPULoadInfo() -> host_cpu_load_info? {
        let count = MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride
        var size = mach_msg_type_number_t(count)
        var info = host_cpu_load_info()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: count) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &size)
            }
        }
        return result == KERN_SUCCESS ? info : nil
    }
}
