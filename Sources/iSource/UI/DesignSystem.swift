import SwiftUI
import Charts
import AppKit

/// Shared SwiftUI building blocks for the popovers — tuned for a native,
/// System-Settings/Control-Center feel (SF Symbols, monospaced digits).
enum DS {
    // Widened from 280 to give the one-step-larger type room to breathe (and to
    // match a native menu-bar popup's footprint).
    static let popupWidth: CGFloat = 300
    /// How many processes a popover's "Top Processes" list can reveal. Only a
    /// few show until the user drags the grip at its bottom to expand it.
    static let popupProcessCap = 25
}

extension Color {
    /// Popover background. A flat #E9ECEE in light mode (sampled from the native
    /// menu-bar / battery popup) with a dark equivalent so it stays correct in
    /// dark mode.
    static let popupBackground = Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        return isDark
            ? NSColor(srgbRed: 0.173, green: 0.173, blue: 0.184, alpha: 1)              // ~#2C2C2F
            : NSColor(srgbRed: 0xE9 / 255.0, green: 0xEC / 255.0, blue: 0xEE / 255.0, alpha: 1)  // #E9ECEE
    })
}

/// Standard popover layout: header (symbol + title) over content, in a padded
/// card on a vibrant material background.
struct PopupScaffold<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                // Resource sign: solid monochrome (adaptive black/white) rather
                // than muddy hierarchical grey, so it reads as a crisp icon.
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(.primary)
                Text(title).font(.title3).fontWeight(.semibold)
                Spacer()
            }
            content()
        }
        .padding(14)
        .frame(width: DS.popupWidth, alignment: .leading)
        // Background (vibrant material, rounded corners, arrow) is supplied by
        // `ArrowedPopover`. Adding one here would double the translucency and its
        // square corners would cut into the rounded ones.
    }
}

/// Big primary readout, e.g. "37%".
struct BigValue: View {
    let text: String
    var caption: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(text)
                .font(.system(size: 40, weight: .semibold, design: .rounded))
                .monospacedDigit()
            if let caption {
                Text(caption).font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}

/// Label–value row.
struct StatRow: View {
    let label: String
    let value: String
    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).foregroundStyle(.primary).monospacedDigit()
        }
        .font(.body)
    }
}

/// Sparkline of recent values. `domainMax == nil` auto-scales to the data;
/// otherwise the Y axis is fixed to `0...domainMax` (use 1 for percentages).
struct Sparkline: View {
    let values: [Double]
    var color: Color = .accentColor
    var domainMax: Double? = nil

    var body: some View {
        let top = domainMax ?? max(0.0001, values.max() ?? 1)
        Chart(Array(values.enumerated()), id: \.offset) { idx, v in
            LineMark(x: .value("t", idx), y: .value("v", v))
                .interpolationMethod(.monotone)
                .foregroundStyle(color)
            AreaMark(x: .value("t", idx), y: .value("v", v))
                .interpolationMethod(.monotone)
                .foregroundStyle(LinearGradient(
                    colors: [color.opacity(0.30), color.opacity(0.02)],
                    startPoint: .top, endPoint: .bottom))
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: 0...top)
        .frame(height: 46)
    }
}

/// "Top processes" list for a popover — name on the left, resource value right.
/// A few rows show by default; drag the grip at the bottom to reveal more or
/// fewer (the popover resizes to fit).
struct PopupProcessSection: View {
    let rows: [(name: String, value: String)]

    private let defaultRows = 5
    private let minRows = 2
    private let rowHeight: CGFloat = 18   // drag sensitivity (≈ one row's height)

    @State private var committedRows: Int?
    @GestureState private var dragTranslation: CGFloat = 0

    private var baseRows: Int { committedRows ?? min(defaultRows, rows.count) }

    private func rows(from base: Int, drag: CGFloat) -> Int {
        min(rows.count, max(minRows, base + Int((drag / rowHeight).rounded())))
    }

    private var shownRows: Int { rows(from: baseRows, drag: dragTranslation) }

    var body: some View {
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Divider().padding(.vertical, 2)
                Text("TOP PROCESSES")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                ForEach(Array(rows.prefix(shownRows).enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 8) {
                        Text(row.name).lineLimit(1).truncationMode(.tail)
                        Spacer(minLength: 8)
                        Text(row.value).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
                if rows.count > minRows { resizeGrip }
            }
        }
    }

    /// Draggable grip that grows/shrinks the visible row count. Uses the global
    /// coordinate space so it tracks the cursor even as the popover resizes.
    private var resizeGrip: some View {
        Capsule()
            .fill(Color.secondary.opacity(0.45))
            .frame(width: 28, height: 3)
            .padding(.top, 6)
            .padding(.bottom, 1)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(coordinateSpace: .global)
                    .updating($dragTranslation) { value, state, _ in state = value.translation.height }
                    .onEnded { value in committedRows = rows(from: baseRows, drag: value.translation.height) }
            )
            .onHover { inside in
                if inside { NSCursor.resizeUpDown.push() } else { NSCursor.pop() }
            }
            .help("Drag to show more or fewer processes")
    }
}

/// Small explanatory note (used where per-process data isn't available).
struct PopupNote: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Divider().padding(.vertical, 2)
            Text(text).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

/// "Show in menu bar" switch. Turning it off calls `onHide` (which removes the
/// status item and closes this popover).
struct PopupVisibilityToggle: View {
    let onHide: () -> Void
    @State private var isOn = true

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Divider().padding(.vertical, 8)   // extra margin around the bottom separator
            Toggle("Show in menu bar", isOn: Binding(
                get: { isOn },
                set: { newValue in
                    isOn = newValue
                    if !newValue { DispatchQueue.main.async(execute: onHide) }
                }
            ))
            .toggleStyle(.switch)
            .controlSize(.mini)
            .font(.subheadline)
        }
    }
}

/// Wraps a graph in a subtle rounded card so several graphs in one popover (e.g.
/// Network's download + upload) read as clearly separate panels.
struct GraphCard<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        content()
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5))
    }
}
