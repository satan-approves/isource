import AppKit

/// Builds the dedicated Processes menu-bar icon: a filled rounded square with a
/// letter knocked out (transparent). As a template image the square adopts the
/// menu-bar tint (white on a dark bar) and the letter shows through.
enum ProcessesIcon {
    static func image(size: CGFloat = 15, letter: String = "R") -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }

            // Filled rounded square.
            let inset = rect.insetBy(dx: 0.5, dy: 0.5)
            let radius = size * 0.28
            NSColor.black.setFill()
            NSBezierPath(roundedRect: inset, xRadius: radius, yRadius: radius).fill()

            // Knock out the letter so it reads as negative space.
            ctx.setBlendMode(.destinationOut)
            let font = NSFont.systemFont(ofSize: size * 0.66, weight: .bold)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
            let glyph = letter as NSString
            let glyphSize = glyph.size(withAttributes: attrs)
            glyph.draw(at: NSPoint(x: (rect.width - glyphSize.width) / 2,
                                   y: (rect.height - glyphSize.height) / 2),
                       withAttributes: attrs)
            ctx.setBlendMode(.normal)
            return true
        }
        image.isTemplate = true
        return image
    }
}
