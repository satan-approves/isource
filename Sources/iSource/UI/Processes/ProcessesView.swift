import SwiftUI

/// The unified Processes window: every process ranked by combined CPU+RAM+disk
/// "heaviness", with a sort-key picker and a heaviest↔lightest toggle. GPU is
/// shown system-wide in the header (no per-process GPU on macOS).
struct ProcessesView: View {
    @ObservedObject var store: ProcessStore

    /// Cap rendered rows for smooth updates; the count note stays honest.
    private let rowCap = 200

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            table
            Divider()
            footer
        }
        .frame(minWidth: 520, minHeight: 440)
        // Native opaque window background (like Activity Monitor) instead of a
        // translucent material that lets the desktop bleed through and washes
        // out the table text.
        .background(.windowBackground)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Label("Processes", systemImage: "list.bullet.rectangle")
                .font(.headline)
            Spacer()
            if let gpu = store.snapshot.systemGPU {
                HStack(spacing: 4) {
                    Image(systemName: "display").foregroundStyle(.secondary)
                    Text("GPU \(Formatters.percent(gpu))").monospacedDigit()
                }
                .font(.callout)
                .help("System-wide GPU (per-process GPU isn't available on macOS)")
            }
            Picker("", selection: $store.sortKey) {
                ForEach(ProcessSortKey.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Button {
                store.heaviestFirst.toggle()
            } label: {
                Image(systemName: store.heaviestFirst ? "arrow.down" : "arrow.up")
            }
            .help(store.heaviestFirst ? "Heaviest first" : "Lightest first")
        }
        .padding(10)
    }

    private var table: some View {
        Table(Array(store.sortedSamples.prefix(rowCap))) {
            TableColumn("Process") { p in
                Text(p.name).lineLimit(1)
            }
            TableColumn("CPU") { p in
                Text(String(format: "%.1f%%", p.cpuPercent)).monospacedDigit()
            }
            .width(min: 56, ideal: 64)
            TableColumn("Memory") { p in
                Text(Formatters.bytes(Double(p.residentBytes))).monospacedDigit()
            }
            .width(min: 80, ideal: 90)
            TableColumn("Disk") { p in
                Text(p.diskBytesPerSec > 0 ? Formatters.bytes(p.diskBytesPerSec) + "/s" : "—")
                    .monospacedDigit()
                    .foregroundStyle(p.diskBytesPerSec > 0 ? .primary : .secondary)
            }
            .width(min: 80, ideal: 96)
            TableColumn("Score") { p in
                Text(String(format: "%.1f", p.score * 100))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(min: 48, ideal: 56)
        }
    }

    private var footer: some View {
        let total = store.snapshot.samples.count
        let shown = min(rowCap, total)
        return HStack {
            Text(total > rowCap ? "Showing top \(shown) of \(total) processes"
                                : "\(total) processes")
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
            Text("Score = 0.5·CPU + 0.3·RAM + 0.2·Disk")
                .font(.caption).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}
