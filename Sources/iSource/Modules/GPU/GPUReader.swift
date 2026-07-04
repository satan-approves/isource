import Foundation

/// System-wide GPU usage. Per-process GPU isn't available on macOS, so this is
/// the only GPU signal we expose (max utilization across all GPUs).
struct GPUUsage: Equatable {
    var utilization: Double = 0   // 0...1
    var hasGPU: Bool = false
}

/// Thin reader around `SystemGPU.utilization()` (IOAccelerator
/// PerformanceStatistics — `Device Utilization %` / `GPU Activity(%)`).
final class GPUReader: MetricReader<GPUUsage> {
    init() { super.init(interval: 1, label: "gpu") }

    override func read() {
        if let util = SystemGPU.utilization() {
            publish(GPUUsage(utilization: util, hasGPU: true))
        } else {
            publish(GPUUsage(utilization: 0, hasGPU: false))
        }
    }
}
