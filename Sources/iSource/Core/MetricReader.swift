import Foundation

/// Minimal periodic metric reader: runs `read()` on a background timer and
/// publishes the latest value to `onUpdate` on the **main queue** (so widgets
/// and SwiftUI views can bind directly).
///
/// This replaces exelban/stats' Kit `Reader<T>`, which is tightly coupled to
/// their SQLite history DB, remote telemetry (`SystemStats`), settings `Store`,
/// and file logger. We keep only the parts that matter here: a repeating timer,
/// a thread-safe latest value, and a callback. The actual metric-collection
/// logic in each concrete reader is ported from stats (MIT).
open class MetricReader<Value> {
    /// Most recent published sample (thread-safe).
    public var value: Value? {
        lock.lock(); defer { lock.unlock() }
        return _value
    }

    /// Delivered on the main queue after every successful `read()`.
    public var onUpdate: ((Value) -> Void)?

    private var _value: Value?
    private let lock = NSLock()
    private let queue: DispatchQueue
    private var timer: DispatchSourceTimer?
    private var intervalSeconds: Int

    public init(interval: Int = 1, label: String) {
        self.intervalSeconds = max(1, interval)
        self.queue = DispatchQueue(label: "com.maxivanov.iSource.reader.\(label)", qos: .utility)
    }

    /// One-time setup before the first read (e.g. prime previous-sample state).
    /// Runs on the reader's background queue.
    open func setup() {}

    /// Collect one sample and call `publish(_:)`. Runs on the background queue.
    open func read() {}

    public final func start() {
        queue.async { [weak self] in self?.setup() }
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + .milliseconds(50), repeating: .seconds(intervalSeconds))
        t.setEventHandler { [weak self] in self?.read() }
        timer = t
        t.resume()
    }

    public final func stop() {
        timer?.cancel()
        timer = nil
    }

    public final func setInterval(_ seconds: Int) {
        let clamped = max(1, seconds)
        guard clamped != intervalSeconds else { return }
        intervalSeconds = clamped
        if timer != nil {
            stop()
            start()
        }
    }

    /// Call from `read()` with a fresh sample. Stores it and notifies on main.
    public final func publish(_ value: Value) {
        lock.lock(); _value = value; lock.unlock()
        DispatchQueue.main.async { [weak self] in self?.onUpdate?(value) }
    }
}
