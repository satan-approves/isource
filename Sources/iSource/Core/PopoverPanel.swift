import AppKit

/// Borderless panel that hosts a SwiftUI popover (with our custom arrow). We
/// position it manually under the status item, which gives full control over the
/// arrow and sidesteps NSPopover's multi-display positioning bug.
///
/// The window is transparent and shadow-less; the SwiftUI `ArrowedPopover` draws
/// the material card, arrow, border, and shadow.
final class PopoverPanel: NSPanel {
    init(hosting: NSView) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        contentView = hosting
    }

    // Allow SwiftUI controls (the visibility toggle) to receive clicks.
    override var canBecomeKey: Bool { true }
}
