import AppKit
import SwiftUI

/// Bridges the AppKit module layer and the SwiftUI settings UI. Owns the five
/// modules, their enabled state, and start/stop + persistence.
///
/// All access is on the main thread (delegate callbacks + SwiftUI bindings), so
/// no explicit actor isolation is needed under the Swift 5 language mode.
final class AppModel: ObservableObject {
    struct ModuleInfo: Identifiable {
        let id: String
        let title: String
        let symbol: String
    }

    @Published private(set) var moduleInfos: [ModuleInfo] = []
    @Published var enabled: [String: Bool] = [:]
    @Published var diskMode: DiskDisplayMode = Settings.shared.diskDisplayMode()

    private var modules: [String: any StatModule] = [:]
    private var order: [String] = []

    func configure(modules: [any StatModule],
                   processStore: ProcessStore,
                   menuProvider: @escaping (any StatModule) -> NSMenu) {
        order = modules.map { $0.id }
        self.modules = Dictionary(uniqueKeysWithValues: modules.map { ($0.id, $0) })
        moduleInfos = modules.map { .init(id: $0.id, title: $0.title, symbol: $0.symbolName) }

        // Force-disable list for development/testing (e.g. ISOURCE_DISABLE=gpu,net).
        let forcedOff = Set((ProcessInfo.processInfo.environment["ISOURCE_DISABLE"] ?? "")
            .split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) })

        var initial: [String: Bool] = [:]
        for m in modules {
            let id = m.id
            m.menuProvider = menuProvider
            m.popupEnv = PopupEnv(processStore: processStore,
                                  onHide: { [weak self] in self?.setEnabled(false, for: id) })
            initial[id] = forcedOff.contains(id) ? false : Settings.shared.isEnabled(id)
        }
        enabled = initial
    }

    /// Desired left-to-right menu-bar order of the metric items. The Processes
    /// "R" button is created afterwards (by AppDelegate), so it lands left of
    /// these. macOS inserts each new status item to the LEFT of existing ones,
    /// so we create them right-to-left (reversed) to realize this order.
    static let menuBarOrder = ["net", "disk", "ram", "cpu", "gpu"]   // Speed, SSD, RAM, CPU, GPU

    func startEnabled() {
        for id in Self.menuBarOrder.reversed() where enabled[id] == true {
            modules[id]?.start()
        }
        // Safety: start any enabled module not covered by the canonical order.
        for id in order where enabled[id] == true && modules[id]?.isRunning == false {
            modules[id]?.start()
        }
    }

    func stopAll() {
        for id in order { modules[id]?.stop() }
    }

    func setEnabled(_ on: Bool, for id: String) {
        enabled[id] = on
        Settings.shared.setEnabled(on, for: id)
        guard let module = modules[id] else { return }
        if on {
            module.start()
        } else {
            module.stop()
        }
    }

    func debugOpenPopover(_ id: String) {
        modules[id]?.debugOpenPopover()
    }

    func setDiskMode(_ mode: DiskDisplayMode) {
        diskMode = mode
        Settings.shared.setDiskDisplayMode(mode)
        modules["disk"]?.refresh()   // update the bar immediately
    }
}
