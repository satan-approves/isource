import Foundation

/// One process's resource usage for the unified ranking. GPU is intentionally
/// absent — macOS exposes no per-process GPU usage; the Processes view shows
/// system-wide GPU separately.
struct ProcSample: Identifiable, Equatable {
    let pid: Int32
    var name: String
    var cpuPercent: Double        // can exceed 100 on multi-core
    var residentBytes: UInt64
    var diskReadBytesPerSec: Double
    var diskWriteBytesPerSec: Double
    var score: Double             // 0...1-ish combined weight (see UnifiedProcessReader)

    var id: Int32 { pid }
    var diskBytesPerSec: Double { diskReadBytesPerSec + diskWriteBytesPerSec }
}

/// Output of the unified reader: ranked processes plus system-wide GPU.
struct ProcessSnapshot: Equatable {
    var samples: [ProcSample] = []
    var systemGPU: Double? = nil
}
