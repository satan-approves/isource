// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "iSource",
    platforms: [
        // The user's Mac runs macOS 26; v14 gives the full modern AppKit/SwiftUI/Charts
        // surface without needing #available gates. Bump freely — it's personal/local.
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "iSource",
            path: "Sources/iSource"
        )
    ],
    // Swift 5 language mode: this app is timer/callback + AppKit-main-thread +
    // heavy C-syscall interop. Swift 6 strict concurrency would require pervasive
    // Sendable/actor annotations across the ported reader code for little benefit
    // in a single-process menu-bar agent. Revisit once the surface stabilizes.
    swiftLanguageModes: [.v5]
)
