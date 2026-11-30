import simd

/// A 2D vector of `Float` components, backed by `SIMD2<Float>`.
public struct Vector2: Hashable, Sendable {
    public var simd: SIMD2<Float>

    @inlinable public var x: Float { get { simd.x } set { simd.x = newValue } }
    @inlinable public var y: Float { get { simd.y } set { simd.y = newValue } }

    @inlinable public init(_ simd: SIMD2<Float>) { self.simd = simd }
    @inlinable public init(_ x: Float, _ y: Float) { simd = SIMD2(x, y) }
    @inlinable public init(x: Float, y: Float) { simd = SIMD2(x, y) }
    @inlinable public init(repeating value: Float) { simd = SIMD2(repeating: value) }

    public static let zero = Vector2(0, 0)
    public static let one = Vector2(1, 1)
    public static let unitX = Vector2(1, 0)
    public static let unitY = Vector2(0, 1)

    @inlinable public var length: Float { simd_length(simd) }
    @inlinable public var lengthSquared: Float { simd_length_squared(simd) }

    /// The unit vector in the same direction, or `.zero` if the length is zero.
    @inlinable public var normalized: Vector2 {
        let l = length
        return l > 0 ? Vector2(simd / l) : .zero
    }

    @inlinable public func dot(_ other: Vector2) -> Float { simd_dot(simd, other.simd) }
    @inlinable public func distance(to other: Vector2) -> Float { simd_distance(simd, other.simd) }

    @inlinable public static func lerp(_ a: Vector2, _ b: Vector2, _ t: Float) -> Vector2 {
        Vector2(simd_mix(a.simd, b.simd, SIMD2(repeating: t)))
    }
}

extension Vector2: AdditiveArithmetic {
    @inlinable public static func + (l: Vector2, r: Vector2) -> Vector2 { Vector2(l.simd + r.simd) }
    @inlinable public static func - (l: Vector2, r: Vector2) -> Vector2 { Vector2(l.simd - r.simd) }
    @inlinable public static prefix func - (v: Vector2) -> Vector2 { Vector2(-v.simd) }
    @inlinable public static func * (l: Vector2, r: Vector2) -> Vector2 { Vector2(l.simd * r.simd) }
    @inlinable public static func / (l: Vector2, r: Vector2) -> Vector2 { Vector2(l.simd / r.simd) }
    @inlinable public static func * (v: Vector2, s: Float) -> Vector2 { Vector2(v.simd * s) }
    @inlinable public static func * (s: Float, v: Vector2) -> Vector2 { Vector2(v.simd * s) }
    @inlinable public static func / (v: Vector2, s: Float) -> Vector2 { Vector2(v.simd / s) }
    @inlinable public static func *= (v: inout Vector2, s: Float) { v.simd *= s }
    @inlinable public static func /= (v: inout Vector2, s: Float) { v.simd /= s }
}

extension Vector2: Codable {
    public init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        self.init(try c.decode(Float.self), try c.decode(Float.self))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(x); try c.encode(y)
    }
}

extension Vector2: CustomStringConvertible {
    public var description: String { "(\(x), \(y))" }
}
