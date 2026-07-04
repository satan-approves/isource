import SwiftUI

/// Rounded-rect body with a small, sharp arrow centered on top — drawn as ONE
/// shape so the vibrant material fills body + arrow seamlessly. The corner radius
/// matches a native macOS popover; the arrow keeps a sharp (pointy) tip.
struct PopoverShape: Shape {
    var arrowWidth: CGFloat = 11
    var arrowHeight: CGFloat = 5
    var corner: CGFloat = 11

    func path(in rect: CGRect) -> Path {
        let bodyTop = rect.minY + arrowHeight
        let cx = rect.midX
        var path = Path(roundedRect: CGRect(x: rect.minX, y: bodyTop,
                                            width: rect.width, height: rect.height - arrowHeight),
                        cornerRadius: corner)
        var arrow = Path()
        arrow.move(to: CGPoint(x: cx - arrowWidth / 2, y: bodyTop))
        arrow.addLine(to: CGPoint(x: cx, y: rect.minY))   // sharp tip
        arrow.addLine(to: CGPoint(x: cx + arrowWidth / 2, y: bodyTop))
        arrow.closeSubpath()
        path.addPath(arrow)
        return path
    }
}

/// Wraps popover content with the arrow+card material, a hairline border, and a
/// soft shadow. The outer padding leaves room for the shadow within the window.
struct ArrowedPopover<Content: View>: View {
    static var arrowHeight: CGFloat { 5 }
    static var shadowPad: CGFloat { 12 }

    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        let shape = PopoverShape()
        content
            .padding(.top, Self.arrowHeight)
            .background(Color.popupBackground, in: shape)
            .overlay(shape.stroke(Color.primary.opacity(0.12), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.28), radius: 7, x: 0, y: 3)
            .padding(Self.shadowPad)
    }
}
