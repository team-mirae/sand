import simd

/// A rotation quaternion, backed by `simd_quatf`. Components are stored as (x, y, z, w).
public struct Quaternion: Hashable, Sendable {
    public var simd: simd_quatf

    @inlinable public var x: Float { simd.vector.x }
    @inlinable public var y: Float { simd.vector.y }
    @inlinable public var z: Float { simd.vector.z }
    @inlinable public var w: Float { simd.vector.w }

    @inlinable public init(_ simd: simd_quatf) { self.simd = simd }
    @inlinable public init(x: Float, y: Float, z: Float, w: Float) {
        simd = simd_quatf(vector: SIMD4(x, y, z, w))
    }

    /// A rotation of `angle` radians around `axis` (normalized internally).
    @inlinable public init(axis: Vector3, angle: Float) {
        simd = simd_quatf(angle: angle, axis: axis.normalized.simd)
    }

    /// The shortest rotation taking direction `from` to direction `to`.
    @inlinable public init(from: Vector3, to: Vector3) {
        simd = simd_quatf(from: from.normalized.simd, to: to.normalized.simd)
    }

    /// Euler angles in radians, applied in yaw (Y), pitch (X), roll (Z) order.
    public init(pitch: Float, yaw: Float, roll: Float) {
        self = Quaternion(axis: .unitY, angle: yaw)
            * Quaternion(axis: .unitX, angle: pitch)
            * Quaternion(axis: .unitZ, angle: roll)
    }

    public static let identity = Quaternion(simd_quatf(ix: 0, iy: 0, iz: 0, r: 1))

    @inlinable public var angle: Float { simd.angle }
    @inlinable public var axis: Vector3 { Vector3(simd.axis) }
    @inlinable public var length: Float { simd.length }
    @inlinable public var normalized: Quaternion { Quaternion(simd.normalized) }
    @inlinable public var conjugate: Quaternion { Quaternion(simd.conjugate) }
    @inlinable public var inverse: Quaternion { Quaternion(simd.inverse) }

    @inlinable public func dot(_ other: Quaternion) -> Float { simd_dot(simd, other.simd) }

    /// Rotates a vector by this quaternion.
    @inlinable public func rotate(_ v: Vector3) -> Vector3 { Vector3(simd.act(v.simd)) }

    /// Spherical interpolation along the shortest arc.
    @inlinable public static func slerp(_ a: Quaternion, _ b: Quaternion, _ t: Float) -> Quaternion {
        Quaternion(simd_slerp(a.simd, b.simd, t))
    }

    /// The 4x4 rotation matrix, ready for a Metal uniform buffer.
    @inlinable public var matrix: simd_float4x4 { simd_float4x4(simd) }

    /// Whether two quaternions represent the same rotation within `tolerance`
    /// (q and -q are the same rotation).
    public func isApproximatelyEqual(to other: Quaternion, tolerance: Float = 1e-5) -> Bool {
        abs(abs(dot(other)) - 1) <= tolerance
    }

    /// Composes rotations: `a * b` applies `b` first, then `a`.
    @inlinable public static func * (l: Quaternion, r: Quaternion) -> Quaternion { Quaternion(l.simd * r.simd) }
    @inlinable public static func *= (l: inout Quaternion, r: Quaternion) { l.simd = l.simd * r.simd }
    @inlinable public static func * (q: Quaternion, v: Vector3) -> Vector3 { q.rotate(v) }
}

extension Quaternion: Codable {
    public init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        self.init(x: try c.decode(Float.self), y: try c.decode(Float.self),
                  z: try c.decode(Float.self), w: try c.decode(Float.self))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(x); try c.encode(y); try c.encode(z); try c.encode(w)
    }
}

extension Quaternion: CustomStringConvertible {
    public var description: String { "Quaternion(\(x), \(y), \(z), \(w))" }
}
