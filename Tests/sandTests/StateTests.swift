import Foundation
import Testing
@testable import sand

final class Counter: Entity {
    var ticks = 0
    var started = 0
    var stopped = 0
    override func start() { started += 1 }
    override func update(_ time: Time) { ticks += 1 }
    override func stop() { stopped += 1 }
    override func save(into record: inout EntityRecord) { record.properties["ticks"] = String(ticks) }
    override func load(from record: EntityRecord) { ticks = record.properties["ticks"].flatMap(Int.init) ?? 0 }
}

@MainActor @Suite struct StateTests {
    @Test func hierarchyAndWorldSpace() {
        let state = State()
        let parent = Entity(name: "parent", transform: Transform(position: Vector3(10, 0, 0)))
        let child = Entity(name: "child", transform: Transform(position: Vector3(1, 0, 0)))
        parent.addChild(child)
        state.add(parent)
        #expect(state.count == 2)
        #expect(state.entity(child.id) === child)
        #expect(child.worldPosition == Vector3(11, 0, 0))

        child.removeFromParent()
        #expect(state.count == 1)
        #expect(child.state == nil)
    }

    @Test func lifecycleAndDisabledSubtrees() {
        let state = State()
        let a = Counter(), b = Counter()
        a.addChild(b)
        state.add(a)
        state.start()
        state.tick(delta: 0.1)
        b.isEnabled = false
        state.tick(delta: 0.1)
        #expect(a.ticks == 2 && b.ticks == 1)
        #expect(a.started == 1 && b.started == 1)
        state.remove(a)
        #expect(a.stopped == 1 && b.stopped == 1)
        #expect(state.count == 0)
    }

    @Test func diskRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "sand-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let disk = Disk(root: dir)

        let state = State()
        state.registry.register(Counter.self)
        let counter = Counter(name: "c", transform: Transform(position: Vector3(1, 2, 3)))
        counter.addChild(Entity(name: "leaf"))
        state.add(counter)
        state.tick(delta: 0.5)
        try disk.save(state, to: "saves/slot1.json")
        #expect(try disk.list("saves") == ["slot1.json"])

        let loaded = State()
        loaded.registry.register(Counter.self)
        try disk.load(loaded, from: "saves/slot1.json")
        let restored = try #require(loaded.entity(counter.id) as? Counter)
        #expect(restored.ticks == 1)
        #expect(restored.transform == counter.transform)
        #expect(restored.children.first?.name == "leaf")
        #expect(loaded.time.frame == 1)
    }

    @Test func diskRejectsEscapingPaths() {
        let disk = Disk(root: URL(filePath: "/tmp/sand-root"))
        #expect(throws: DiskError.invalidPath("../etc/passwd")) { try disk.url(for: "../etc/passwd") }
        #expect(throws: DiskError.invalidPath("/etc/passwd")) { try disk.url(for: "/etc/passwd") }
        #expect(throws: DiskError.notFound("missing")) { try disk.read("missing") }
    }

    @Test func engineRunsFixedFrames() async throws {
        struct TestGame: Game {
            static var configuration: Configuration { Configuration(tickRate: 240, maxFrames: 12) }
            func start(_ engine: Engine) { engine.state.add(Counter()) }
        }
        let dir = FileManager.default.temporaryDirectory.appending(path: "sand-tests-\(UUID().uuidString)")
        let engine = try Engine(configuration: TestGame.configuration, disk: Disk(root: dir))
        try await engine.run(TestGame())
        #expect(engine.phase == .stopped)
        #expect(engine.state.time.frame == 12)
        #expect((engine.state.roots.first as? Counter)?.ticks == 12)
    }
}
