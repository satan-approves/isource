import SwiftUI

struct RAMPopupView: View {
    @ObservedObject var store: ModuleStore<RAMUsage>
    @ObservedObject var processStore: ProcessStore
    let onHide: () -> Void

    var body: some View {
        PopupScaffold(title: "Memory", symbol: "memorychip") {
            let ram = store.current ?? RAMUsage()
            BigValue(text: Formatters.percent(ram.usedFraction), caption: "used")
            GraphCard { Sparkline(values: store.history, color: .purple, domainMax: 1) }
            VStack(spacing: 4) {
                StatRow(label: "Used", value: Formatters.bytes(ram.used))
                StatRow(label: "Free", value: Formatters.bytes(ram.free))
                StatRow(label: "App", value: Formatters.bytes(ram.app))
                StatRow(label: "Wired", value: Formatters.bytes(ram.wired))
                StatRow(label: "Compressed", value: Formatters.bytes(ram.compressed))
            }
            PopupProcessSection(rows: topRows)
            PopupVisibilityToggle(onHide: onHide)
        }
    }

    private var topRows: [(name: String, value: String)] {
        processStore.snapshot.samples
            .sorted { $0.residentBytes > $1.residentBytes }
            .prefix(DS.popupProcessCap)
            .map { ($0.name, Formatters.bytes(Double($0.residentBytes))) }
    }
}
