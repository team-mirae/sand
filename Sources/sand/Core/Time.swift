/// Timing information passed to every update.
public struct Time: Sendable, Hashable, Codable {
    /// Seconds since the previous update (fixed: `1 / tickRate`).
    public var delta: Double
    /// Seconds of simulated time since the state began.
    public var elapsed: Double
    /// Number of updates since the state began.
    public var frame: UInt64

    public init(delta: Double, elapsed: Double, frame: UInt64) {
        self.delta = delta
        self.elapsed = elapsed
        self.frame = frame
    }
}
