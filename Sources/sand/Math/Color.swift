/// An RGBA color with straight (non-premultiplied) alpha, components 0...1.
public struct Color: Hashable, Codable, Sendable {
    public var r: Float, g: Float, b: Float, a: Float

    public init(_ r: Float, _ g: Float, _ b: Float, _ a: Float = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    /// `Color(hex: 0xRRGGBB)`.
    public init(hex: UInt32, alpha: Float = 1) {
        self.init(Float((hex >> 16) & 0xFF) / 255, Float((hex >> 8) & 0xFF) / 255,
                  Float(hex & 0xFF) / 255, alpha)
    }

    public static let white = Color(1, 1, 1)
    public static let black = Color(0, 0, 0)
    public static let clear = Color(0, 0, 0, 0)

    public var simd: SIMD4<Float> { SIMD4(r, g, b, a) }

    public func withAlpha(_ alpha: Float) -> Color { Color(r, g, b, alpha) }

    public static func lerp(_ x: Color, _ y: Color, _ t: Float) -> Color {
        Color(x.r + (y.r - x.r) * t, x.g + (y.g - x.g) * t, x.b + (y.b - x.b) * t, x.a + (y.a - x.a) * t)
    }
}
