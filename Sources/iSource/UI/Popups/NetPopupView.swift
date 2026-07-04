import SwiftUI

struct NetPopupView: View {
    @ObservedObject var store: ModuleStore<NetUsage>
    let onHide: () -> Void

    var body: some View {
        PopupScaffold(title: "Network", symbol: "arrow.up.arrow.down") {
            let net = store.current ?? NetUsage()
            HStack(spacing: 18) {
                Label(Formatters.bytes(net.downloadBytesPerSec) + "/s", systemImage: "arrow.down")
                    .foregroundStyle(.primary)
                Label(Formatters.bytes(net.uploadBytesPerSec) + "/s", systemImage: "arrow.up")
                    .foregroundStyle(.primary)
            }
            .font(.system(.title2, design: .rounded))
            .monospacedDigit()

            // Download graph on top (teal), upload graph below it (purple), each
            // framed in its own card with a comfortable gap between them.
            VStack(spacing: 14) {
                GraphCard { Sparkline(values: store.history, color: .teal) }
                GraphCard { Sparkline(values: store.history2, color: .purple) }
            }
            PopupVisibilityToggle(onHide: onHide)
        }
    }
}
