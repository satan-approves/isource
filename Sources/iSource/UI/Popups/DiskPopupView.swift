import SwiftUI

struct DiskPopupView: View {
    @ObservedObject var store: ModuleStore<DiskUsage>
    @ObservedObject var processStore: ProcessStore
    let onHide: () -> Void

    var body: some View {
        PopupScaffold(title: "SSD", symbol: "internaldrive") {
            let disk = store.current ?? DiskUsage()
            BigValue(text: Formatters.percent(disk.usedFraction), caption: "used")
            GraphCard { Sparkline(values: store.history, color: .orange, domainMax: 1) }
            VStack(spacing: 4) {
                StatRow(label: disk.volumeName.isEmpty ? "Volume" : disk.volumeName,
                        value: "\(Formatters.bytes(Double(disk.used))) / \(Formatters.bytes(Double(disk.total)))")
                StatRow(label: "Free", value: Formatters.bytes(Double(disk.free)))
                StatRow(label: "Read", value: Formatters.bytes(disk.readBytesPerSec) + "/s")
                StatRow(label: "Write", value: Formatters.bytes(disk.writeBytesPerSec) + "/s")
            }
            PopupProcessSection(rows: topRows)
            PopupVisibilityToggle(onHide: onHide)
        }
    }

    private var topRows: [(name: String, value: String)] {
        processStore.snapshot.samples
            .filter { $0.diskBytesPerSec > 0 }
            .sorted { $0.diskBytesPerSec > $1.diskBytesPerSec }
            .prefix(DS.popupProcessCap)
            .map { ($0.name, Formatters.bytes($0.diskBytesPerSec) + "/s") }
    }
}
