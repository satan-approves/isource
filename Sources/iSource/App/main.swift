import AppKit

// Executable entry point. SwiftPM treats `main.swift` as the program entry, so
// the top-level statements below run on launch.
//
// iSource is a menu-bar *agent*: `.accessory` activation policy means no Dock
// icon and no main menu bar — it lives only as status items in the menu bar.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
