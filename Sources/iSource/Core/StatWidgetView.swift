import AppKit

/// Compact two-line menu-bar widget (iStat-style): a small label on top and the
/// value below — e.g.
///
///     RAM           ↓1.2M
///     81%           ↑0.3M
///
/// When the value contains a newline (network ↓/↑, SSD R/W) it renders two equal
/// value lines instead of label+value. The view has a **fixed width** so the bar
/// never jitters as the numbers change, and draws directly (centered, tight) to
/// fit the menu-bar height.
///
/// Tweakables: `labelSize` / `valueSize` / `dualSize` (fonts) and the per-module
/// width passed in by `StatModuleBase`.
final class StatWidgetView: NSView {
    // Fonts — adjust here to taste.
    private let labelSize: CGFloat = 8
    private let valueSize: CGFloat = 10
    private let dualSize: CGFloat = 9

    private let label: String
    private let fixedWidth: CGFloat

    private var topText: String
    private var bottomText = ""
    private var twoLineValue = false

    init(label: String, width: CGFloat) {
        self.label = label
        self.fixedWidth = width
        self.topText = label
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: NSStatusBar.system.thickness))
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override var intrinsicContentSize: NSSize {
        NSSize(width: fixedWidth, height: NSStatusBar.system.thickness)
    }

    /// Let clicks fall through to the status-item button beneath.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// `value` with a newline → two value lines; otherwise label-on-top + value.
    func setValue(_ value: String) {
        if let nl = value.firstIndex(of: "\n") {
            topText = String(value[..<nl])
            bottomText = String(value[value.index(after: nl)...])
            twoLineValue = true
        } else {
            topText = label
            bottomText = value
            twoLineValue = false
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let topFont = twoLineValue
            ? NSFont.monospacedDigitSystemFont(ofSize: dualSize, weight: .medium)
            : NSFont.systemFont(ofSize: labelSize, weight: .semibold)
        let bottomFont = twoLineValue
            ? NSFont.monospacedDigitSystemFont(ofSize: dualSize, weight: .medium)
            : NSFont.monospacedDigitSystemFont(ofSize: valueSize, weight: .medium)
        // Both lines use the full label color so the resource name is as legible
        // as its value (secondary grey was barely readable on the menu bar).
        let topColor = NSColor.labelColor

        let topAttrs: [NSAttributedString.Key: Any] = [.font: topFont, .foregroundColor: topColor]
        let bottomAttrs: [NSAttributedString.Key: Any] = [.font: bottomFont, .foregroundColor: NSColor.labelColor]

        // Lay the two lines out on FIXED reference line heights (not each mode's
        // own glyph sizes), snapped to whole pixels. Otherwise a two-line value
        // widget (Network ↓/↑, SSD R/W) — whose lines are both `dualSize` — centres
        // differently from a label+value widget and ends up ~1px lower. Anchoring
        // every widget to the same reference baselines keeps them all aligned.
        let refBottomH = ("0" as NSString).size(withAttributes:
            [.font: NSFont.monospacedDigitSystemFont(ofSize: valueSize, weight: .medium)]).height
        let refTopH = ("M" as NSString).size(withAttributes:
            [.font: NSFont.systemFont(ofSize: labelSize, weight: .semibold)]).height
        let startY = (max(0, (bounds.height - (refTopH + refBottomH)) / 2)).rounded()
        let bottomY = startY
        let topY = (startY + refBottomH).rounded()

        let topSize = (topText as NSString).size(withAttributes: topAttrs)
        let bottomSize = (bottomText as NSString).size(withAttributes: bottomAttrs)

        // Two-line values (↓/↑ speed, R/W) are LEFT-aligned so the leading icon
        // and first digit stay put while only trailing digits grow. Label+value
        // stays centered.
        let leftInset: CGFloat = 4
        let topX = twoLineValue ? leftInset : ((bounds.width - topSize.width) / 2).rounded()
        let bottomX = twoLineValue ? leftInset : ((bounds.width - bottomSize.width) / 2).rounded()

        (bottomText as NSString).draw(at: NSPoint(x: bottomX, y: bottomY), withAttributes: bottomAttrs)
        (topText as NSString).draw(at: NSPoint(x: topX, y: topY), withAttributes: topAttrs)
    }
}
