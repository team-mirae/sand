import simd

/// A 3D vector of `Float` components, backed by `SIMD3<Float>`.
///
/// sand uses a right-handed coordinate system: +X right, +Y up, -Z forward.
public struct Vector3: Hashable, Sendable {
    public var simd: SIMD3<Float>

    @inlinable public var x: Float { get { simd.x } set { simd.x = newValue } }
    @inlinable public var y: Float { get { simd.y } set { simd.y = newValue } }
    @inlinable public var z: Float { get { simd.z } set { simd.z = newValue } }

    @inlinable public init(_ simd: SIMD3<Float>) { self.simd = simd }
    @inlinable public init(_ x: Float, _ y: Float, _ z: Float) { simd = SIMD3(x, y, z) }
    @inlinable public init(x: Float, y: Float, z: Float) { simd = SIMD3(x, y, z) }
    @inlinable public init(repeating value: Float) { simd = SIMD3(repeating: value) }
    @inlinable public init(_ xy: Vector2, z: Float) { simd = SIMD3(xy.x, xy.y, z) }

    public static let zero = Vector3(0, 0, 0)
    public static let one = Vector3(1, 1, 1)
    public static let unitX = Vector3(1, 0, 0)
    public static let unitY = Vector3(0, 1, 0)
    public static let unitZ = Vector3(0, 0, 1)
    public static let right = unitX
    public static let up = unitY
    public static let forward = Vector3(0, 0, -1)

    @inlinable public var xy: Vector2 { Vector2(x, y) }
    @inlinable public var length: Float { simd_length(simd) }
    @inlinable public var lengthSquared: Float { simd_length_squared(simd) }

    /// The unit vector in the same direction, or `.zero` if the length is zero.
    @inlinable public var normalized: Vector3 {
        let l = length
        return l > 0 ? Vector3(simd / l) : .zero
    }

    @inlinable public func dot(_ other: Vector3) -> Float { simd_dot(simd, other.simd) }
    @inlinable public func cross(_ other: Vector3) -> Vector3 { Vector3(simd_cross(simd, other.simd)) }
    @inlinable public func distance(to other: Vector3) -> Float { simd_distance(simd, other.simd) }

    @inlinable public static func lerp(_ a: Vector3, _ b: Vector3, _ t: Float) -> Vector3 {
        Vector3(simd_mix(a.simd, b.simd, SIMD3(repeating: t)))
    }
}

extension Vector3: AdditiveArithmetic {
    @inlinable public static func + (l: Vector3, r: Vector3) -> Vector3 { Vector3(l.simd + r.simd) }
    @inlinable public static func - (l: Vector3, r: Vector3) -> Vector3 { Vector3(l.simd - r.simd) }
    @inlinable public static prefix func - (v: Vector3) -> Vector3 { Vector3(-v.simd) }
    @inlinable public static func * (l: Vector3, r: Vector3) -> Vector3 { Vector3(l.simd * r.simd) }
    @inlinable public static func / (l: Vector3, r: Vector3) -> Vector3 { Vector3(l.simd / r.simd) }
    @inlinable public static func * (v: Vector3, s: Float) -> Vector3 { Vector3(v.simd * s) }
    @inlinable public static func * (s: Float, v: Vector3) -> Vector3 { Vector3(v.simd * s) }
    @inlinable public static func / (v: Vector3, s: Float) -> Vector3 { Vector3(v.simd / s) }
    @inlinable public static func *= (v: inout Vector3, s: Float) { v.simd *= s }
    @inlinable public static func /= (v: inout Vector3, s: Float) { v.simd /= s }
}

extension Vector3: Codable {
    public init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        self.init(try c.decode(Float.self), try c.decode(Float.self), try c.decode(Float.self))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(x); try c.encode(y); try c.encode(z)
    }
}

extension Vector3: CustomStringConvertible {
    public var description: String { "(\(x), \(y), \(z))" }
}
