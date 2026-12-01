import sand

/// sandbox: a chess game showing off sand's renderer, input and persistence.
/// Press V to glide between a 2D bird's-eye board and a 3D orbit view.
@main
struct Sandbox: Game {
    static var configuration: Configuration {
        Configuration(name: "sand chess", bundleIdentifier: "com.teammirae.sandbox", tickRate: 120,
                      window: WindowConfiguration(width: 1100, height: 900))
    }

    let chess = ChessController()

    func start(_ engine: Engine) {
        chess.start(engine)
    }

    func update(_ engine: Engine, time: Time) {
        chess.update(engine, time: time)
    }

    func stop(_ engine: Engine) {
        chess.stop(engine)
    }
}
