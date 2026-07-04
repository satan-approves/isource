import Foundation
import Combine

enum ProcessSortKey: String, CaseIterable, Identifiable {
    case total, cpu, memory, disk
    var id: String { rawValue }
    var label: String {
        switch self {
        case .total: return "Total"
        case .cpu: return "CPU"
        case .memory: return "Memory"
        case .disk: return "Disk"
        }
    }
}

/// Observable state for the Processes window: the latest snapshot plus the sort
/// controls (which column, heaviest- or lightest-first).
final class ProcessStore: ObservableObject {
    @Published var snapshot = ProcessSnapshot()
    @Published var sortKey: ProcessSortKey = .total
    @Published var heaviestFirst: Bool = true

    /// Processes ordered by the current sort key + direction.
    var sortedSamples: [ProcSample] {
        let samples = snapshot.samples
        let ordered: [ProcSample]
        switch sortKey {
        case .total:  ordered = samples.sorted { $0.score > $1.score }
        case .cpu:    ordered = samples.sorted { $0.cpuPercent > $1.cpuPercent }
        case .memory: ordered = samples.sorted { $0.residentBytes > $1.residentBytes }
        case .disk:   ordered = samples.sorted { $0.diskBytesPerSec > $1.diskBytesPerSec }
        }
        return heaviestFirst ? ordered : ordered.reversed()
    }
}
