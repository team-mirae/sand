/// How a mesh's surface is shaded.
public struct Material: Sendable {
    /// Base color; alpha below 1 makes the surface translucent.
    public var color: Color
    /// Multiplied with `color`. Textures with transparency are drawn in the translucent pass.
    public var texture: Texture?
    /// Lit surfaces receive the directional light; unlit ones show their color as-is.
    public var isLit: Bool
    /// Strength of the specular highlight, 0 for matte.
    public var specular: Float

    public init(color: Color = .white, texture: Texture? = nil, isLit: Bool = true, specular: Float = 0) {
        self.color = color
        self.texture = texture
        self.isLit = isLit
        self.specular = specular
    }

    var isTranslucent: Bool { color.a < 1 || texture != nil }
}

/// Attach to an ``Entity`` to draw it.
public struct Renderable: Sendable {
    public var mesh: Mesh
    public var material: Material
    public var isVisible: Bool

    public init(mesh: Mesh, material: Material = Material(), isVisible: Bool = true) {
        self.mesh = mesh
        self.material = material
        self.isVisible = isVisible
    }
}

/// Scene-wide rendering settings.
public struct RenderSettings: Sendable {
    public var clearColor: Color
    /// Direction the light travels (from the light toward the scene).
    public var lightDirection: Vector3
    public var lightColor: Color
    public var ambientColor: Color
    /// Specular exponent.
    public var shininess: Float
    /// Color surfaces fade toward with distance (usually the sky or clear color).
    public var fogColor: Color
    /// Exponential-squared fog density per world unit; 0 disables fog.
    public var fogDensity: Float

    public init(clearColor: Color = Color(0.08, 0.08, 0.1),
                lightDirection: Vector3 = Vector3(-0.4, -1, -0.6),
                lightColor: Color = Color(0.85, 0.85, 0.8),
                ambientColor: Color = Color(0.35, 0.35, 0.4),
                shininess: Float = 32,
                fogColor: Color = Color(0.6, 0.7, 0.8),
                fogDensity: Float = 0) {
        self.clearColor = clearColor
        self.lightDirection = lightDirection
        self.lightColor = lightColor
        self.ambientColor = ambientColor
        self.shininess = shininess
        self.fogColor = fogColor
        self.fogDensity = fogDensity
    }
}
