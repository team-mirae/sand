/// The live world: every entity in play plus the simulation clock.
///
/// A state can be saved to a ``StateRecord`` and restored from one, which is
/// how ``Disk`` persists games.
@MainActor
public final class State {
    public private(set) var roots: [Entity] = []
    public private(set) var time = Time(delta: 0, elapsed: 0, frame: 0)
    public private(set) var isRunning = false
    /// Types used to recreate entity subclasses when loading.
    public var registry = EntityRegistry()

    private var index: [ObjectID: Entity] = [:]

    public init() {}

    /// Number of entities in the state, including descendants.
    public var count: Int { index.count }

    public func entity(_ id: ObjectID) -> Entity? { index[id] }

    /// Every entity, depth-first from each root.
    public var allEntities: [Entity] {
        var result: [Entity] = []
        result.reserveCapacity(index.count)
        for root in roots { root.forEachInSubtree { result.append($0) } }
        return result
    }

    // MARK: Membership

    /// Adds an entity (and its subtree) as a root, moving it out of any previous parent or state.
    public func add(_ entity: Entity) {
        entity.removeFromParent()
        roots.append(entity)
        attach(entity)
    }

    /// Removes an entity and its subtree from the state.
    public func remove(_ entity: Entity) {
        guard entity.state === self else { return }
        entity.removeFromParent()
    }

    public func removeAll() {
        for root in roots { detach(root) }
        roots.removeAll()
    }

    func removeRoot(_ entity: Entity) {
        guard entity.state === self else { return }
        roots.removeAll { $0 === entity }
        detach(entity)
    }

    func attach(_ entity: Entity) {
        entity.forEachInSubtree { e in
            precondition(index[e.id] == nil || index[e.id] === e, "Duplicate entity id \(e.id)")
            index[e.id] = e
            e.state = self
        }
        if isRunning { entity.forEachInSubtree { $0.start() } }
    }

    func detach(_ entity: Entity) {
        if isRunning { entity.forEachInSubtree { $0.stop() } }
        entity.forEachInSubtree { e in
            index[e.id] = nil
            e.state = nil
        }
    }

    // MARK: Simulation

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        for entity in allEntities { entity.start() }
    }

    /// Advances the clock by `delta` seconds and updates every enabled entity.
    public func tick(delta: Double) {
        time.delta = delta
        time.elapsed += delta
        time.frame += 1
        let snapshot = roots
        for root in snapshot { update(root) }
    }

    private func update(_ entity: Entity) {
        // Skip entities removed earlier in this tick, and disabled subtrees.
        guard entity.state === self, entity.isEnabled else { return }
        entity.update(time)
        for child in entity.children { update(child) }
    }

    public func stop() {
        guard isRunning else { return }
        for entity in allEntities { entity.stop() }
        isRunning = false
    }

    // MARK: Persistence

    public func record() -> StateRecord {
        StateRecord(time: time, entities: roots.map { $0.record() })
    }

    /// Replaces the contents of this state with a saved record.
    public func load(_ record: StateRecord) throws {
        guard record.version <= StateRecord.currentVersion else {
            throw StateError.unsupportedVersion(record.version)
        }
        removeAll()
        time = record.time
        for entityRecord in record.entities {
            add(Entity.make(from: entityRecord, registry: registry))
        }
    }
}

/// The on-disk form of a ``State``.
public struct StateRecord: Codable, Sendable, Hashable {
    public static let currentVersion = 1

    public var version: Int
    public var time: Time
    public var entities: [EntityRecord]

    public init(version: Int = StateRecord.currentVersion, time: Time, entities: [EntityRecord]) {
        self.version = version
        self.time = time
        self.entities = entities
    }
}

public enum StateError: Error, Equatable {
    case unsupportedVersion(Int)
}
