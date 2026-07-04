import SwiftUI

/// Settings window: a switch per menu-bar metric. Styled as a native grouped
/// form (System Settings look).
struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section {
                ForEach(model.moduleInfos) { info in
                    Toggle(isOn: binding(for: info.id)) {
                        Label(info.title, systemImage: info.symbol)
                    }
                }
            } header: {
                Text("Menu Bar")
            } footer: {
                Text("Choose which metrics appear in the menu bar.")
            }

            Section("SSD") {
                Picker("Display", selection: Binding(
                    get: { model.diskMode },
                    set: { model.setDiskMode($0) }
                )) {
                    Text("Used capacity").tag(DiskDisplayMode.capacity)
                    Text("Read / write activity").tag(DiskDisplayMode.activity)
                }
                .pickerStyle(.menu)
            }
        }
        .formStyle(.grouped)
        .frame(width: 380, height: 380)
    }

    private func binding(for id: String) -> Binding<Bool> {
        Binding(
            get: { model.enabled[id] ?? true },
            set: { model.setEnabled($0, for: id) }
        )
    }
}
