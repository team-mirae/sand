import simd

/// An object placed in the world: it has a ``Transform``, may have a parent and
/// children, and receives lifecycle callbacks while it belongs to a ``State``.
///
/// Subclass to add behaviour. To have a subclass survive save and load, register
/// it with ``EntityRegistry`` and override ``save(into:)`` / ``load(from:)``.
@MainActor
open class Entity: Object {
    public var transform: Transform
    public private(set) weak var parent: Entity?
    public private(set) var children: [Entity] = []
    /// The state this entity currently belongs to, if any.
    public internal(set) weak var state: State?
    /// Disabled entities (and their descendants) are skipped by updates.
    public var isEnabled = true
    /// What to draw for this entity, if anything. Not persisted by save/load.
    public var renderable: Renderable?

    public required init(name: String = "", id: ObjectID = ObjectID(), transform: Transform = .identity) {
        self.transform = transform
        super.init(name: name, id: id)
    }

    /// The name used to recreate this type when loading. Defaults to the type name.
    open class var kind: String { String(describing: self) }

    // MARK: Lifecycle

    /// Called once when the entity enters a running state.
    open func start() {}
    /// Called every tick while enabled.
    open func update(_ time: Time) {}
    /// Called once when the entity leaves the state or the engine stops.
    open func stop() {}

    // MARK: Persistence

    /// Write subclass data into the record. Call `super`.
    open func save(into record: inout EntityRecord) {}
    /// Read subclass data back from the record. Call `super`.
    open func load(from record: EntityRecord) {}

    // MARK: Hierarchy

    public func addChild(_ child: Entity) {
        precondition(child !== self, "An entity cannot be its own child")
        precondition(!isDescendant(of: child), "Adding \(child) would create a cycle")
        child.removeFromParent()
        child.parent = self
        children.append(child)
        state?.attach(child)
    }

    public func removeFromParent() {
        guard let parent else {
            state?.removeRoot(self)
            return
        }
        parent.children.removeAll { $0 === self }
        self.parent = nil
        state?.detach(self)
    }

    public func isDescendant(of other: Entity) -> Bool {
        var node = parent
        while let current = node {
            if current === other { return true }
            node = current.parent
        }
        return false
    }

    /// Depth-first traversal of this entity and all descendants.
    public func forEachInSubtree(_ body: (Entity) -> Void) {
        body(self)
        for child in children { child.forEachInSubtree(body) }
    }

    // MARK: World space

    public var worldMatrix: simd_float4x4 {
        guard let parent else { return transform.matrix }
        return parent.worldMatrix * transform.matrix
    }

    public var worldPosition: Vector3 {
        let p = worldMatrix.columns.3
        return Vector3(p.x, p.y, p.z)
    }

    public var worldRotation: Quaternion {
        guard let parent else { return transform.rotation }
        return parent.worldRotation * transform.rotation
    }
}

/// The on-disk form of an ``Entity`` and its subtree.
public struct EntityRecord: Codable, Sendable, Hashable {
    public var kind: String
    public var id: ObjectID
    public var name: String
    public var isEnabled: Bool
    public var transform: Transform
    public var children: [EntityRecord]
    /// Free-form subclass data. Values are strings so records stay human-readable.
    public var properties: [String: String]

    public init(kind: String, id: ObjectID, name: String, isEnabled: Bool = true,
                transform: Transform, children: [EntityRecord] = [], properties: [String: String] = [:]) {
        self.kind = kind
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.transform = transform
        self.children = children
        self.properties = properties
    }
}

/// Maps ``EntityRecord/kind`` back to an ``Entity`` subclass when loading.
@MainActor
public struct EntityRegistry {
    private var types: [String: Entity.Type] = [Entity.kind: Entity.self]

    public init() {}

    public mutating func register(_ type: Entity.Type) {
        types[type.kind] = type
    }

    /// Unknown kinds load as plain ``Entity`` so a save never fails to open.
    public func type(for kind: String) -> Entity.Type {
        types[kind] ?? Entity.self
    }
}

extension Entity {
    public func record() -> EntityRecord {
        var record = EntityRecord(kind: Self.kind, id: id, name: name, isEnabled: isEnabled,
                                  transform: transform, children: children.map { $0.record() })
        save(into: &record)
        return record
    }

    public static func make(from record: EntityRecord, registry: EntityRegistry) -> Entity {
        let entity = registry.type(for: record.kind).init(name: record.name, id: record.id,
                                                          transform: record.transform)
        entity.isEnabled = record.isEnabled
        entity.load(from: record)
        for child in record.children {
            entity.addChild(make(from: child, registry: registry))
        }
        return entity
    }
}
