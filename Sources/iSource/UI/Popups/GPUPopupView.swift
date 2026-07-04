import SwiftUI

struct GPUPopupView: View {
    @ObservedObject var store: ModuleStore<GPUUsage>
    let onHide: () -> Void

    var body: some View {
        PopupScaffold(title: "GPU", symbol: "display") {
            let gpu = store.current ?? GPUUsage()
            if gpu.hasGPU {
                BigValue(text: Formatters.percent(gpu.utilization), caption: "utilization")
                GraphCard { Sparkline(values: store.history, color: .green, domainMax: 1) }
            } else {
                Text("No GPU utilization available")
                    .foregroundStyle(.secondary).font(.body)
            }
            PopupVisibilityToggle(onHide: onHide)
        }
    }
}
