import simd

/// Position, rotation and scale relative to a parent (or the world, for roots).
public struct Transform: Hashable, Codable, Sendable {
    public var position: Vector3
    public var rotation: Quaternion
    public var scale: Vector3

    public init(position: Vector3 = .zero, rotation: Quaternion = .identity, scale: Vector3 = .one) {
        self.position = position
        self.rotation = rotation
        self.scale = scale
    }

    public static let identity = Transform()

    /// Translation * rotation * scale.
    public var matrix: simd_float4x4 {
        var m = rotation.matrix
        m.columns.0 *= scale.x
        m.columns.1 *= scale.y
        m.columns.2 *= scale.z
        m.columns.3 = SIMD4(position.simd, 1)
        return m
    }

    public var forward: Vector3 { rotation.rotate(.forward) }
    public var right: Vector3 { rotation.rotate(.right) }
    public var up: Vector3 { rotation.rotate(.up) }
}
