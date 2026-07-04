import AppKit

/// Wraps an `NSStatusItem`. Two flavors:
///   • a compact two-line text widget (CPU/GPU/RAM/SSD/Net) with a **fixed width**
///   • an icon item (the Processes "R" button)
///
/// Left-click invokes `onLeftClick` (toggles the SwiftUI popover / opens a
/// window); right-click (or control-click) shows `rightClickMenu`.
final class MenuBarItem {
    let statusItem: NSStatusItem

    var onLeftClick: ((NSStatusBarButton) -> Void)?
    var rightClickMenu: NSMenu?

    private var widget: StatWidgetView?
    var button: NSStatusBarButton? { statusItem.button }

    /// Two-line text widget with a fixed bar width. `autosaveName` gives the item
    /// a stable, persisted slot so hiding then re-showing a metric puts it back
    /// where it was instead of shoving the row (which pushed items — the R button
    /// especially — under the notch and made them vanish).
    init(label: String, width: CGFloat, accessibility: String, autosaveName: String) {
        statusItem = NSStatusBar.system.statusItem(withLength: width)
        statusItem.autosaveName = autosaveName
        let view = StatWidgetView(label: label, width: width)
        widget = view
        if let button = statusItem.button {
            button.toolTip = accessibility
            view.frame = button.bounds
            view.autoresizingMask = [.width, .height]
            button.addSubview(view)
            wireClicks(button)
        }
    }

    /// Icon item (template image adopts the menu-bar tint).
    init(image: NSImage, accessibility: String, autosaveName: String) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = autosaveName
        if let button = statusItem.button {
            image.isTemplate = true
            button.image = image
            button.toolTip = accessibility
            wireClicks(button)
        }
    }

    private func wireClicks(_ button: NSStatusBarButton) {
        button.target = self
        button.action = #selector(handleClick)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc private func handleClick() {
        guard let button = statusItem.button else { return }
        let event = NSApp.currentEvent
        let isRight = event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.control) == true

        if isRight, let menu = rightClickMenu {
            statusItem.menu = menu
            button.performClick(nil)
            statusItem.menu = nil
        } else {
            onLeftClick?(button)
        }
    }

    /// Update the widget value. No-op for icon items.
    func setText(_ text: String) {
        widget?.setValue(text)
    }

    func remove() {
        NSStatusBar.system.removeStatusItem(statusItem)
    }
}
