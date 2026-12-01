import CoreGraphics

/// Draws a 2D overlay (HUD, menus) over the 3D view with Core Graphics.
/// The context's origin is the bottom-left; units are points. AppKit text drawing works too.
public typealias OverlayDrawer = @MainActor (_ context: CGContext, _ size: CGSize) -> Void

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
    /// Open a window and render with Metal. `nil` runs headless.
    public var window: WindowConfiguration?

    public init(name: String = "sand",
                bundleIdentifier: String = "com.teammirae.sand",
                tickRate: Double = 60,
                maxFrames: UInt64? = nil,
                window: WindowConfiguration? = nil) {
        precondition(tickRate > 0, "tickRate must be positive")
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.tickRate = tickRate
        self.maxFrames = maxFrames
        self.window = window
    }
}

/// Owns the state, disk, input and camera, and drives the fixed-timestep game loop.
@MainActor
public final class Engine {
    public enum Phase: Sendable, Equatable {
        case idle, running, stopping, stopped
    }

    public static let version = "0.2.0"

    public let configuration: Configuration
    public let state: State
    public let disk: Disk
    public let input = Input()
    public var camera = Camera()
    public var renderSettings = RenderSettings()
    /// Redrawn every display frame on top of the 3D view, when set.
    public var overlay: OverlayDrawer?
    public private(set) var phase: Phase = .idle

    private var host: AppHost?
    private var accumulator: Double = 0

    public init(configuration: Configuration = Configuration(), disk: Disk? = nil) throws {
        self.configuration = configuration
        self.state = State()
        self.disk = try disk ?? Disk.applicationSupport(bundleIdentifier: configuration.bundleIdentifier)
    }

    /// The window title (no-op when headless).
    public var title: String {
        get { host?.title ?? configuration.name }
        set { host?.title = newValue }
    }

    /// Asks the loop to finish after the current tick.
    public func stop() {
        if phase == .running { phase = .stopping }
    }

    /// Runs `game` until ``stop()`` is called, the window closes, or `maxFrames` is reached.
    ///
    /// Simulation advances in fixed steps of `1 / tickRate`. With a window, ticks
    /// are driven by the display; headless, by a clock.
    public func run(_ game: some Game) async throws {
        precondition(phase == .idle, "An engine can only run once")
        phase = .running

        if let window = configuration.window {
            host = try AppHost(engine: self, configuration: window) { [unowned self] elapsed in
                try advance(by: elapsed, game: game)
            }
        }

        try await game.start(self)
        state.start()

        if let host {
            host.run()
            self.host = nil
            if let error = host.error { throw error }
        } else {
            try await runHeadless(game)
        }

        state.stop()
        try await game.stop(self)
        phase = .stopped
    }

    /// Runs as many fixed ticks as `seconds` of real time allow (capped, so a stall cannot spiral).
    func advance(by seconds: Double, game: some Game) throws {
        let step = 1.0 / configuration.tickRate
        accumulator = min(accumulator + seconds, step * 8)
        while accumulator >= step, phase == .running {
            try tick(game, step: step)
            accumulator -= step
        }
    }

    private func tick(_ game: some Game, step: Double) throws {
        try game.update(self, time: state.time)
        state.tick(delta: step)
        input.endTick()
        if let max = configuration.maxFrames, state.time.frame >= max { stop() }
    }

    private func runHeadless(_ game: some Game) async throws {
        let clock = ContinuousClock()
        let step = 1.0 / configuration.tickRate
        var last = clock.now
        while phase == .running {
            try await clock.sleep(until: last + .seconds(step))
            let now = clock.now
            try advance(by: (now - last) / .seconds(1), game: game)
            last = now
        }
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
    func update(_ engine: Engine, time: Time) throws
    /// Called once after the last tick.
    func stop(_ engine: Engine) async throws
}

extension Game {
    public static var configuration: Configuration { Configuration() }
    public func start(_ engine: Engine) async throws {}
    public func update(_ engine: Engine, time: Time) throws {}
    public func stop(_ engine: Engine) async throws {}

    /// Lets a `Game` be the program's `@main` type.
    public static func main() async throws {
        let engine = try Engine(configuration: configuration)
        try await engine.run(Self())
    }
}
