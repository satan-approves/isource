import AppKit
import SwiftUI

/// Owns the app lifecycle, the per-metric modules (via `AppModel`), the
/// status-item dropdown menus, and the SwiftUI settings window.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = AppModel()
    private var settingsWindow: NSWindow?

    // Unified Processes feature
    private let processReader = UnifiedProcessReader()
    private let processStore = ProcessStore()
    private var processesItem: MenuBarItem?
    private var processesWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let modules = AppDelegate.makeModules()
        model.configure(modules: modules, processStore: processStore) { [weak self] module in
            self?.makeMenu(title: module.title) ?? NSMenu()
        }
        model.startEnabled()

        setupProcessesItem()
        processReader.onUpdate = { [weak self] snapshot in
            self?.processStore.snapshot = snapshot
            if ProcessInfo.processInfo.environment["ISOURCE_DEBUG"] != nil {
                let byCPU = snapshot.samples.sorted { $0.cpuPercent > $1.cpuPercent }.prefix(4)
                    .map { "\($0.name)=\(String(format: "%.0f", $0.cpuPercent))%" }.joined(separator: ", ")
                NSLog("iSource[proc]: %d procs, gpu=%@, topCPU: %@",
                      snapshot.samples.count,
                      snapshot.systemGPU.map { String(format: "%.0f%%", $0 * 100) } ?? "n/a",
                      byCPU)
            }
        }
        processReader.start()

        NSLog("iSource: launched — %d modules + processes", modules.count)

        // Dev: auto-open the Processes window for visual verification.
        if ProcessInfo.processInfo.environment["ISOURCE_OPEN_PROCESSES"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                self?.openProcesses()
            }
        }

        // Dev: render the bar widgets to a PNG (no screen-recording permission needed).
        if let path = ProcessInfo.processInfo.environment["ISOURCE_RENDER_SAMPLE"] {
            AppDelegate.renderWidgetSample(to: path)
        }

        // Dev: open a metric popover and log its anchor geometry. The env value
        // may name a module (e.g. ISOURCE_OPEN_POPOVER=net); anything else → cpu.
        if let flag = ProcessInfo.processInfo.environment["ISOURCE_OPEN_POPOVER"] {
            let moduleID = ["cpu", "gpu", "ram", "disk", "net"].contains(flag) ? flag : "cpu"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                self?.model.debugOpenPopover(moduleID)
            }
        }

        // Dev: render a popover to a PNG to verify layout without clicking.
        if let path = ProcessInfo.processInfo.environment["ISOURCE_RENDER_POPUP"] {
            AppDelegate.renderPopupSample(to: path)
        }
    }

    private static func renderPopupSample(to path: String) { MainActor.assumeIsolated {
        let store = ModuleStore<CPULoad>()
        for v in [0.2, 0.35, 0.5, 0.42, 0.37] {
            store.push(CPULoad(totalUsage: v, systemLoad: v * 0.4, userLoad: v * 0.6, idleLoad: 1 - v), scalar: v)
        }
        let ps = ProcessStore()
        ps.snapshot = ProcessSnapshot(samples: [
            ProcSample(pid: 1, name: "Brave Browser Helper (Renderer)", cpuPercent: 84, residentBytes: 1_900_000_000, diskReadBytesPerSec: 0, diskWriteBytesPerSec: 0, score: 0.4),
            ProcSample(pid: 2, name: "Warp", cpuPercent: 22, residentBytes: 560_000_000, diskReadBytesPerSec: 0, diskWriteBytesPerSec: 0, score: 0.2),
            ProcSample(pid: 3, name: "WindowServer", cpuPercent: 14, residentBytes: 420_000_000, diskReadBytesPerSec: 0, diskWriteBytesPerSec: 0, score: 0.1),
            ProcSample(pid: 4, name: "Telegram", cpuPercent: 7, residentBytes: 900_000_000, diskReadBytesPerSec: 0, diskWriteBytesPerSec: 0, score: 0.08),
            ProcSample(pid: 5, name: "kernel_task", cpuPercent: 5, residentBytes: 300_000_000, diskReadBytesPerSec: 0, diskWriteBytesPerSec: 0, score: 0.05),
        ], systemGPU: 0.5)

        let view = ArrowedPopover { CPUPopupView(store: store, processStore: ps, onHide: {}) }
            .background(Color(white: 0.16))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let img = renderer.nsImage,
              let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: path))
        NSLog("iSource: wrote popup sample to %@", path)
    } }

    /// Composites sample widgets onto a dark (menu-bar-like) strip and writes a PNG.
    private static func renderWidgetSample(to path: String) {
        let h = NSStatusBar.system.thickness
        let samples: [(String, CGFloat, String)] = [
            ("CPU", 21, "37%"), ("GPU", 21, "100%"), ("RAM", 21, "81%"),
            ("SSD", 33, "89%"), ("Network", 33, "↓12.3M\n↑0.3M"), ("SSD", 33, "R240M\nW9M"),
        ]
        let gap: CGFloat = 6
        let totalW = samples.reduce(20) { $0 + $1.1 + gap }
        let container = NSView(frame: NSRect(x: 0, y: 0, width: totalW, height: h))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor(white: 0.13, alpha: 1).cgColor
        container.appearance = NSAppearance(named: .darkAqua)

        var x: CGFloat = 10
        for (label, w, value) in samples {
            let v = StatWidgetView(label: label, width: w)
            v.frame = NSRect(x: x, y: 0, width: w, height: h)
            v.setValue(value)
            container.addSubview(v)
            x += w + gap
        }
        guard let rep = container.bitmapImageRepForCachingDisplay(in: container.bounds) else { return }
        container.cacheDisplay(in: container.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
            NSLog("iSource: wrote widget sample to %@", path)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stopAll()
        processReader.stop()
    }

    // MARK: - Processes

    private func setupProcessesItem() {
        let item = MenuBarItem(image: ProcessesIcon.image(), accessibility: "Processes",
                               autosaveName: "iSource.processes")
        item.rightClickMenu = makeMenu(title: "Processes")
        item.onLeftClick = { [weak self] _ in self?.openProcesses() }
        processesItem = item
    }

    @objc private func openProcesses() {
        if processesWindow == nil {
            let hosting = NSHostingController(rootView: ProcessesView(store: processStore))
            let window = NSWindow(contentViewController: hosting)
            window.title = "Processes"
            window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 560, height: 480))
            processesWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        processesWindow?.center()
        processesWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: - Menu

    /// Dropdown shown when a status item is clicked. (Phase 4 replaces the
    /// click with a SwiftUI popover and keeps this as the right-click menu.)
    private func makeMenu(title: String) -> NSMenu {
        let menu = NSMenu()
        let header = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())
        let settings = menu.addItem(withTitle: "Settings…",
                                    action: #selector(openSettings),
                                    keyEquivalent: ",")
        settings.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit iSource",
                     action: #selector(NSApplication.terminate(_:)),
                     keyEquivalent: "q")
        return menu
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let hosting = NSHostingController(rootView: SettingsView(model: model))
            let window = NSWindow(contentViewController: hosting)
            window.title = "iSource Settings"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.center()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: - Modules

    private static func makeModules() -> [any StatModule] {
        [
            StatModuleBase(
                id: "cpu", title: "CPU", symbolName: "cpu", barWidth: 21, reader: CPUReader(),
                format: { Formatters.percent($0.totalUsage) },
                scalar: { $0.totalUsage },
                popup: { store, env in AnyView(CPUPopupView(store: store, processStore: env.processStore, onHide: env.onHide)) }),

            StatModuleBase(
                id: "gpu", title: "GPU", symbolName: "display", barWidth: 21, reader: GPUReader(),
                format: { $0.hasGPU ? Formatters.percent($0.utilization) : "n/a" },
                scalar: { $0.utilization },
                popup: { store, env in AnyView(GPUPopupView(store: store, onHide: env.onHide)) }),

            StatModuleBase(
                id: "ram", title: "RAM", symbolName: "memorychip", barWidth: 21, reader: RAMReader(),
                format: { Formatters.percent($0.usedFraction) },
                scalar: { $0.usedFraction },
                popup: { store, env in AnyView(RAMPopupView(store: store, processStore: env.processStore, onHide: env.onHide)) }),

            StatModuleBase(
                id: "disk", title: "SSD", symbolName: "internaldrive", barWidth: 33, reader: DiskReader(),
                format: { usage in
                    let mode = ProcessInfo.processInfo.environment["ISOURCE_DISK_MODE"]
                        .flatMap(DiskDisplayMode.init(rawValue:)) ?? Settings.shared.diskDisplayMode()
                    switch mode {
                    case .capacity:
                        return Formatters.percent(usage.usedFraction)
                    case .activity:
                        return "R\(Formatters.speedShort(usage.readBytesPerSec))\nW\(Formatters.speedShort(usage.writeBytesPerSec))"
                    }
                },
                scalar: { $0.usedFraction },
                popup: { store, env in AnyView(DiskPopupView(store: store, processStore: env.processStore, onHide: env.onHide)) }),

            StatModuleBase(
                id: "net", title: "Network", symbolName: "arrow.up.arrow.down", barWidth: 40, reader: NetReader(),
                format: { "↓\(Formatters.speedShort($0.downloadBytesPerSec))\n↑\(Formatters.speedShort($0.uploadBytesPerSec))" },
                scalar: { $0.downloadBytesPerSec },     // download → top graph
                scalar2: { $0.uploadBytesPerSec },      // upload → bottom graph
                popup: { store, env in AnyView(NetPopupView(store: store, onHide: env.onHide)) }),
        ]
    }
}
