import Foundation

/// A stable, globally unique identifier for an ``Object``. Survives save and load.
public struct ObjectID: Hashable, Codable, Sendable, CustomStringConvertible {
    public let rawValue: UUID

    public init() { rawValue = UUID() }
    public init(_ rawValue: UUID) { self.rawValue = rawValue }

    public var description: String { rawValue.uuidString }

    public init(from decoder: Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(UUID.self)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(rawValue)
    }
}

/// The root of sand's object model: anything with an identity and a name.
///
/// Engine objects live on the main actor; the game loop, state and entities are
/// all single-threaded by design. Hand work to other actors explicitly.
@MainActor
open class Object: Identifiable {
    public nonisolated let id: ObjectID
    public var name: String

    public init(name: String = "", id: ObjectID = ObjectID()) {
        self.id = id
        self.name = name
    }
}

extension Object: CustomStringConvertible {
    public nonisolated var description: String { "\(type(of: self))(\(id))" }
}
