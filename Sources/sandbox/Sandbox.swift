import sand

/// A spinning entity that remembers its spin speed across saves.
final class Spinner: Entity {
    var speed: Float = .pi // radians per second

    override func update(_ time: Time) {
        transform.rotation *= Quaternion(axis: .up, angle: speed * Float(time.delta))
    }

    override func save(into record: inout EntityRecord) {
        super.save(into: &record)
        record.properties["speed"] = String(speed)
    }

    override func load(from record: EntityRecord) {
        super.load(from: record)
        speed = record.properties["speed"].flatMap(Float.init) ?? speed
    }
}

@main
struct Sandbox: Game {
    static var configuration: Configuration {
        Configuration(name: "sandbox", bundleIdentifier: "com.teammirae.sandbox", maxFrames: 120)
    }

    func start(_ engine: Engine) {
        engine.state.registry.register(Spinner.self)

        let spinner = Spinner(name: "Spinner", transform: Transform(position: Vector3(0, 1, -5)))
        let moon = Entity(name: "Moon", transform: Transform(position: Vector3(2, 0, 0), scale: Vector3(repeating: 0.25)))
        spinner.addChild(moon)
        engine.state.add(spinner)

        print("sand \(Engine.version) — \(engine.configuration.name), data at \(engine.disk.root.path(percentEncoded: false))")
    }

    func update(_ engine: Engine, time: Time) {
        if time.frame % 30 == 0, let moon = engine.state.allEntities.first(where: { $0.name == "Moon" }) {
            print(String(format: "t=%.2fs  moon world position %@", time.elapsed, moon.worldPosition.description))
        }
    }

    func stop(_ engine: Engine) throws {
        try engine.disk.save(engine.state, to: "saves/latest.json")
        let reloaded = State()
        reloaded.registry.register(Spinner.self)
        try engine.disk.load(reloaded, from: "saves/latest.json")
        print("Saved and reloaded \(reloaded.count) entities at frame \(reloaded.time.frame).")
    }
}
