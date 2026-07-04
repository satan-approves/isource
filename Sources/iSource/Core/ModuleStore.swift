import Foundation
import Combine

/// Observable bridge from a reader to its SwiftUI popover: the latest typed
/// value plus a rolling history of a scalar (for the sparkline). An optional
/// second series supports popovers that plot two lines — e.g. Network's separate
/// download and upload graphs.
final class ModuleStore<Value>: ObservableObject {
    @Published var current: Value?
    @Published var history: [Double] = []
    @Published var history2: [Double] = []

    private let capacity: Int
    init(capacity: Int = 60) { self.capacity = capacity }

    func push(_ value: Value, scalar: Double, scalar2: Double? = nil) {
        current = value
        append(scalar, to: &history)
        if let scalar2 { append(scalar2, to: &history2) }
    }

    private func append(_ v: Double, to series: inout [Double]) {
        series.append(v)
        if series.count > capacity { series.removeFirst(series.count - capacity) }
    }
}
