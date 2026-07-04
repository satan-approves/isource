import AppKit
import SwiftUI

/// Runtime context handed to each popover: the shared per-process snapshot (for
/// the "top processes" list) and an action to hide this metric from the menu bar.
struct PopupEnv {
    let processStore: ProcessStore
    let onHide: () -> Void
}

/// A metric that can show a menu-bar item: CPU, GPU, RAM, SSD, Network.
/// The protocol is intentionally non-generic so all modules live in one array;
/// the concrete `StatModuleBase` carries the reader's value type.
protocol StatModule: AnyObject {
    var id: String { get }          // stable key: "cpu", "gpu", "ram", "disk", "net"
    var title: String { get }       // display name: "CPU", "Network"
    var symbolName: String { get }  // SF Symbol shown in the bar
    var isRunning: Bool { get }

    /// Supplies the right-click menu for a freshly-created status item. Injected
    /// by the app so menu actions (Settings…, Quit) live in one place.
    var menuProvider: ((any StatModule) -> NSMenu)? { get set }
    var menuBarItem: MenuBarItem? { get }
    /// Injected before start so popovers can list processes and hide the metric.
    var popupEnv: PopupEnv? { get set }

    func start()
    func stop()
    /// Re-render the bar text from the last reading (e.g. after a display-mode change).
    func refresh()
    /// Dev: open the popover programmatically and log geometry.
    func debugOpenPopover()
}

/// Generic module: owns a `MetricReader`, a `MenuBarItem`, a `ModuleStore`
/// (history for the popover), and closures to format the bar text, extract the
/// sparkline scalar, and build the SwiftUI detail view.
class StatModuleBase<Value>: StatModule {
    let id: String
    let title: String
    let symbolName: String
    let barWidth: CGFloat
    let reader: MetricReader<Value>
    let store = ModuleStore<Value>()

    private let format: (Value) -> String
    private let scalar: (Value) -> Double
    private let scalar2: ((Value) -> Double)?   // optional 2nd sparkline series (Network up/down)
    private let makePopup: (ModuleStore<Value>, PopupEnv) -> AnyView

    private(set) var item: MenuBarItem?
    private var panel: PopoverPanel?
    private var outsideClickMonitor: Any?
    private var closeAllObserver: NSObjectProtocol?

    var menuProvider: ((any StatModule) -> NSMenu)?
    var menuBarItem: MenuBarItem? { item }
    var popupEnv: PopupEnv?
    var isRunning: Bool { item != nil }

    init(id: String,
         title: String,
         symbolName: String,
         barWidth: CGFloat = 32,
         reader: MetricReader<Value>,
         format: @escaping (Value) -> String,
         scalar: @escaping (Value) -> Double,
         scalar2: ((Value) -> Double)? = nil,
         popup: @escaping (ModuleStore<Value>, PopupEnv) -> AnyView) {
        self.id = id
        self.title = title
        self.symbolName = symbolName
        self.barWidth = barWidth
        self.reader = reader
        self.format = format
        self.scalar = scalar
        self.scalar2 = scalar2
        self.makePopup = popup
    }

    func start() {
        guard item == nil else { return }
        let it = MenuBarItem(label: title, width: barWidth, accessibility: title,
                             autosaveName: "iSource.metric.\(id)")
        it.setText("–")
        it.rightClickMenu = menuProvider?(self)
        it.onLeftClick = { [weak self] button in self?.togglePopover(from: button) }
        item = it

        reader.onUpdate = { [weak self] value in
            guard let self else { return }
            self.item?.setText(self.format(value))
            self.store.push(value, scalar: self.scalar(value), scalar2: self.scalar2.map { $0(value) })
            if ProcessInfo.processInfo.environment["ISOURCE_DEBUG"] != nil {
                NSLog("iSource[%@]: %@", self.id, self.format(value))
            }
        }
        if let cached = reader.value { it.setText(format(cached)) }
        reader.start()
    }

    func stop() {
        reader.stop()
        reader.onUpdate = nil
        closePopover()
        item?.remove()
        item = nil
    }

    func refresh() {
        if let value = reader.value {
            item?.setText(format(value))
        }
    }

    /// Dev (ISOURCE_OPEN_POPOVER): open the popover and log the residual gap
    /// between the button's bottom and the popover's arrow tip (should be ~0).
    func debugOpenPopover() {
        guard let button = item?.button else { return }
        openPopover(from: button)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, let button = self.item?.button, let win = button.window,
                  let pframe = self.panel?.frame else { return }
            let btn = win.convertToScreen(button.convert(button.bounds, to: nil))
            let arrowTipY = pframe.maxY - ArrowedPopover<AnyView>.shadowPad
            NSLog("iSource[\(self.id)] popover GAP=\(btn.minY - arrowTipY)")
        }
    }

    private func togglePopover(from button: NSStatusBarButton) {
        if panel != nil {
            closePopover()
        } else {
            openPopover(from: button)
        }
    }

    private func openPopover(from button: NSStatusBarButton) {
        guard let env = popupEnv, let buttonWindow = button.window else { return }

        // Close any other module's popover first.
        NotificationCenter.default.post(name: .iSourceCloseAllPopovers, object: self)

        // Observe the SwiftUI content's size so the panel tracks it — this is how
        // the resizable "Top Processes" list grows/shrinks the popover live.
        let root = ArrowedPopover { self.makePopup(self.store, env) }
            .background(GeometryReader { geo in
                Color.clear
                    .onAppear { [weak self] in self?.resizePanel(to: geo.size, from: button) }
                    .onChange(of: geo.size) { [weak self] _, newSize in
                        self?.resizePanel(to: newSize, from: button)
                    }
            })
        let host = NSHostingView(rootView: root)
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        host.frame = NSRect(origin: .zero, size: size)

        let newPanel = PopoverPanel(hosting: host)
        newPanel.setContentSize(size)
        positionPanel(newPanel, size: size, from: button, buttonWindow: buttonWindow)
        NSApp.activate(ignoringOtherApps: true)
        newPanel.makeKeyAndOrderFront(nil)   // key so the visibility toggle responds
        panel = newPanel

        installDismissHandlers()
    }

    /// Resize the open popover to fit its (possibly changed) SwiftUI content,
    /// keeping the arrow tip anchored under the status item.
    private func resizePanel(to size: CGSize, from button: NSStatusBarButton) {
        guard let panel, size.width > 1, size.height > 1,
              let buttonWindow = button.window else { return }
        if abs(panel.frame.width - size.width) < 0.5,
           abs(panel.frame.height - size.height) < 0.5 { return }
        panel.setContentSize(size)
        positionPanel(panel, size: size, from: button, buttonWindow: buttonWindow)
    }

    /// Place the panel so the arrow tip (shadowPad below the panel top) sits at
    /// the button's bottom-center — correct on any display, no NSPopover bug. The
    /// top stays pinned, so growth is downward.
    private func positionPanel(_ panel: NSPanel, size: CGSize,
                               from button: NSStatusBarButton, buttonWindow: NSWindow) {
        let btn = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let originX = btn.midX - size.width / 2
        let originY = btn.minY - size.height + ArrowedPopover<AnyView>.shadowPad
        panel.setFrameOrigin(NSPoint(x: originX, y: originY))
    }

    private func closePopover() {
        panel?.orderOut(nil)
        panel = nil
        removeDismissHandlers()
    }

    private func installDismissHandlers() {
        removeDismissHandlers()
        // Clicks outside the app (other apps / desktop).
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            self?.closePopover()
        }
        // Another module opening its popover.
        closeAllObserver = NotificationCenter.default.addObserver(
            forName: .iSourceCloseAllPopovers, object: nil, queue: nil
        ) { [weak self] note in
            if (note.object as AnyObject) !== self { self?.closePopover() }
        }
    }

    private func removeDismissHandlers() {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
        if let observer = closeAllObserver {
            NotificationCenter.default.removeObserver(observer)
            closeAllObserver = nil
        }
    }
}

extension Notification.Name {
    static let iSourceCloseAllPopovers = Notification.Name("iSourceCloseAllPopovers")
}
