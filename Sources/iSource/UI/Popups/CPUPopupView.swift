import SwiftUI

struct CPUPopupView: View {
    @ObservedObject var store: ModuleStore<CPULoad>
    @ObservedObject var processStore: ProcessStore
    let onHide: () -> Void

    var body: some View {
        PopupScaffold(title: "CPU", symbol: "cpu") {
            let load = store.current ?? CPULoad()
            BigValue(text: Formatters.percent(load.totalUsage), caption: "total")
            GraphCard { Sparkline(values: store.history, color: .blue, domainMax: 1) }
            VStack(spacing: 4) {
                StatRow(label: "System", value: Formatters.percent(load.systemLoad))
                StatRow(label: "User", value: Formatters.percent(load.userLoad))
                StatRow(label: "Idle", value: Formatters.percent(load.idleLoad))
            }
            PopupProcessSection(rows: topRows)
            PopupVisibilityToggle(onHide: onHide)
        }
    }

    private var topRows: [(name: String, value: String)] {
        processStore.snapshot.samples
            .sorted { $0.cpuPercent > $1.cpuPercent }
            .prefix(DS.popupProcessCap)
            .map { ($0.name, String(format: "%.0f%%", $0.cpuPercent)) }
    }
}
