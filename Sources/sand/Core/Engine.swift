/// Settings an engine is created with.
public struct Configuration: Sendable {
    /// Human-readable game name.
    public var name: String
    /// Reverse-DNS identifier; also names the game's data directories.
    public var bundleIdentifier: String
    /// Fixed simulation updates per second.
    public var tickRate: Double
    /// Stop automatically after this many ticks (handy for tests and headless runs).
    public var maxFrames: UInt64?

    public init(name: String = "sand",
                bundleIdentifier: String = "com.teammirae.sand",
                tickRate: Double = 60,
                maxFrames: UInt64? = nil) {
        precondition(tickRate > 0, "tickRate must be positive")
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.tickRate = tickRate
        self.maxFrames = maxFrames
    }
}

/// Owns the state and disk, and drives the fixed-timestep game loop.
@MainActor
public final class Engine {
    public enum Phase: Sendable, Equatable {
        case idle, running, stopping, stopped
    }

    public static let version = "0.1.0"

    public let configuration: Configuration
    public let state: State
    public let disk: Disk
    public private(set) var phase: Phase = .idle

    public init(configuration: Configuration = Configuration(), disk: Disk? = nil) throws {
        self.configuration = configuration
        self.state = State()
        self.disk = try disk ?? Disk.applicationSupport(bundleIdentifier: configuration.bundleIdentifier)
    }

    /// Asks the loop to finish after the current tick.
    public func stop() {
        if phase == .running { phase = .stopping }
    }

    /// Runs `game` until ``stop()`` is called or `maxFrames` is reached.
    ///
    /// Simulation advances in fixed steps of `1 / tickRate`; if the loop falls
    /// behind it catches up with extra ticks (capped, so a stall cannot spiral).
    public func run(_ game: some Game) async throws {
        precondition(phase == .idle, "An engine can only run once")
        phase = .running

        let clock = ContinuousClock()
        let step = 1.0 / configuration.tickRate
        let stepDuration = Duration.seconds(step)
        let maxCatchUp = 8

        try await game.start(self)
        state.start()

        var next = clock.now + stepDuration
        loop: while phase == .running {
            var ticks = 0
            while clock.now >= next, ticks < maxCatchUp {
                try await game.update(self, time: state.time)
                state.tick(delta: step)
                next += stepDuration
                ticks += 1
                if let max = configuration.maxFrames, state.time.frame >= max { stop() }
                if phase != .running { break loop }
            }
            if ticks == maxCatchUp { next = clock.now + stepDuration } // drop the backlog
            try await clock.sleep(until: next)
        }

        state.stop()
        try await game.stop(self)
        phase = .stopped
    }
}

/// The entry point for a game built on sand.
///
/// ```swift
/// @main
/// struct MyGame: Game {
///     func start(_ engine: Engine) { engine.state.add(Entity(name: "Player")) }
/// }
/// ```
@MainActor
public protocol Game {
    /// Settings used by the default ``main()``.
    static var configuration: Configuration { get }
    init()
    /// Called once before the first tick. Populate `engine.state` here.
    func start(_ engine: Engine) async throws
    /// Called every tick, before entities update.
    func update(_ engine: Engine, time: Time) async throws
    /// Called once after the last tick.
    func stop(_ engine: Engine) async throws
}

extension Game {
    public static var configuration: Configuration { Configuration() }
    public func start(_ engine: Engine) async throws {}
    public func update(_ engine: Engine, time: Time) async throws {}
    public func stop(_ engine: Engine) async throws {}

    /// Lets a `Game` be the program's `@main` type.
    public static func main() async throws {
        let engine = try Engine(configuration: configuration)
        try await engine.run(Self())
    }
}
