import Foundation
import Darwin
import AppKit  // NSRunningApplication for localized names

/// Builds the unified per-process ranking from `libproc`:
///   • CPU%   — Δ(`pti_total_user + pti_total_system`) / Δwallclock           (proc_pidinfo)
///   • Memory — `ri_phys_footprint` (fallback `pti_resident_size`)             (proc_pid_rusage)
///   • Disk   — Δ(`ri_diskio_bytesread/byteswritten`) / Δt                      (proc_pid_rusage)
/// then a normalized weighted `score`. GPU is not per-process on macOS, so it's
/// reported system-wide in the snapshot, not folded into the score.
///
/// Permissions: own-user processes resolve fully unprivileged. `proc_pid_rusage`
/// can return non-zero (EPERM) for other-user/root processes — we degrade
/// gracefully (disk = 0, memory from task info) rather than dropping them.
final class UnifiedProcessReader: MetricReader<ProcessSnapshot> {
    private struct Prev {
        var cpuTicks: UInt64    // raw pti_total_user + pti_total_system (mach time units)
        var diskRead: UInt64
        var diskWrite: UInt64
        var time: Date
    }

    private var prev: [pid_t: Prev] = [:]
    private var nameCache: [pid_t: String] = [:]

    private var coreCount: Double = 1
    private var totalRAM: Double = 1
    private var nsPerTick: Double = 1       // mach time unit → nanoseconds
    private let refDiskBytesPerSec: Double = 1_000_000_000   // 1 GB/s normalization reference
    private let wCPU = 0.5, wRAM = 0.3, wDisk = 0.2

    init() { super.init(interval: 2, label: "proc") }

    override func setup() {
        coreCount = Double(max(1, ProcessInfo.processInfo.activeProcessorCount))
        var mem: UInt64 = 0
        var len = MemoryLayout<UInt64>.size
        if sysctlbyname("hw.memsize", &mem, &len, nil, 0) == 0 {
            totalRAM = Double(mem)
        }
        // proc_taskinfo CPU times are in mach time units, not nanoseconds — on
        // Apple Silicon these differ (~41.67 ns/tick). Convert via the timebase.
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        if tb.denom != 0 { nsPerTick = Double(tb.numer) / Double(tb.denom) }
    }

    override func read() {
        let now = Date()
        var samples: [ProcSample] = []
        var seen = Set<pid_t>()

        for pid in Self.allPIDs() where pid > 0 {
            // CPU + resident memory
            var ti = proc_taskinfo()
            let tiSize = Int32(MemoryLayout<proc_taskinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &ti, tiSize) == tiSize else { continue }
            let cpuTicks = ti.pti_total_user + ti.pti_total_system
            var resident = ti.pti_resident_size

            // Disk I/O + phys_footprint (may be denied for other-user processes)
            var diskRead: UInt64 = 0
            var diskWrite: UInt64 = 0
            var hasDisk = false
            var rusage = rusage_info_v4()
            let rc = withUnsafeMutablePointer(to: &rusage) { ptr -> Int32 in
                ptr.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
                }
            }
            if rc == 0 {
                diskRead = rusage.ri_diskio_bytesread
                diskWrite = rusage.ri_diskio_byteswritten
                if rusage.ri_phys_footprint > 0 { resident = rusage.ri_phys_footprint }
                hasDisk = true
            }

            seen.insert(pid)

            // Rates from the delta vs. the previous tick.
            var cpuPercent = 0.0
            var readRate = 0.0
            var writeRate = 0.0
            if let p = prev[pid] {
                let dt = now.timeIntervalSince(p.time)
                if dt > 0 {
                    if cpuTicks >= p.cpuTicks {
                        let deltaNs = Double(cpuTicks - p.cpuTicks) * nsPerTick
                        cpuPercent = deltaNs / (dt * 1_000_000_000) * 100
                    }
                    if hasDisk {
                        if diskRead >= p.diskRead { readRate = Double(diskRead - p.diskRead) / dt }
                        if diskWrite >= p.diskWrite { writeRate = Double(diskWrite - p.diskWrite) / dt }
                    }
                }
            }
            prev[pid] = Prev(cpuTicks: cpuTicks, diskRead: diskRead, diskWrite: diskWrite, time: now)

            // Normalized weighted score.
            let cpuShare = cpuPercent / (100 * coreCount)
            let ramShare = Double(resident) / totalRAM
            let diskShare = min(1.0, (readRate + writeRate) / refDiskBytesPerSec)
            let score = wCPU * cpuShare + wRAM * ramShare + wDisk * diskShare

            samples.append(ProcSample(
                pid: pid,
                name: name(for: pid),
                cpuPercent: cpuPercent,
                residentBytes: resident,
                diskReadBytesPerSec: readRate,
                diskWriteBytesPerSec: writeRate,
                score: score
            ))
        }

        // Forget processes that have exited.
        for pid in prev.keys where !seen.contains(pid) {
            prev.removeValue(forKey: pid)
            nameCache.removeValue(forKey: pid)
        }

        samples.sort { $0.score > $1.score }
        publish(ProcessSnapshot(samples: samples, systemGPU: SystemGPU.utilization()))
    }

    private func name(for pid: pid_t) -> String {
        if let cached = nameCache[pid] { return cached }
        let resolved: String
        if let app = NSRunningApplication(processIdentifier: pid),
           let localized = app.localizedName, !localized.isEmpty {
            resolved = localized
        } else {
            var buffer = [CChar](repeating: 0, count: 1024)
            resolved = proc_name(pid, &buffer, UInt32(buffer.count)) > 0
                ? String(cString: buffer)
                : "pid \(pid)"
        }
        nameCache[pid] = resolved
        return resolved
    }

    private static func allPIDs() -> [pid_t] {
        let maxPids = 8192
        var pids = [pid_t](repeating: 0, count: maxPids)
        let returned = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids,
                                     Int32(maxPids * MemoryLayout<pid_t>.size))
        guard returned > 0 else { return [] }
        return Array(pids.prefix(Int(returned) / MemoryLayout<pid_t>.size))
    }
}
