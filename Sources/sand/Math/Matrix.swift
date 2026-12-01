import simd

/// Matrix helpers. sand uses right-handed view space and reversed-Z clip depth:
/// the near plane maps to depth 1 and the far plane to 0, which keeps precision
/// even across very large view distances.
extension simd_float4x4 {
    public static let identity = matrix_identity_float4x4

    public init(translation t: Vector3) {
        self = matrix_identity_float4x4
        columns.3 = SIMD4(t.simd, 1)
    }

    public init(scale s: Vector3) {
        self = simd_float4x4(diagonal: SIMD4(s.simd, 1))
    }

    public init(rotation q: Quaternion) {
        self = simd_float4x4(q.simd)
    }

    /// Translation * rotation * scale.
    public init(translation t: Vector3, rotation q: Quaternion, scale s: Vector3) {
        var m = simd_float4x4(q.simd)
        m.columns.0 *= s.x
        m.columns.1 *= s.y
        m.columns.2 *= s.z
        m.columns.3 = SIMD4(t.simd, 1)
        self = m
    }

    /// Right-handed perspective projection with reversed depth (near = 1, far = 0).
    public static func perspective(fovY: Float, aspect: Float, near: Float, far: Float) -> simd_float4x4 {
        let ys = 1 / tan(fovY * 0.5)
        let xs = ys / aspect
        let zs = near / (far - near)
        return simd_float4x4(columns: (
            SIMD4(xs, 0, 0, 0),
            SIMD4(0, ys, 0, 0),
            SIMD4(0, 0, zs, -1),
            SIMD4(0, 0, far * near / (far - near), 0)
        ))
    }

    /// Right-handed orthographic projection with reversed depth (near = 1, far = 0).
    public static func orthographic(left: Float, right: Float, bottom: Float, top: Float,
                                    near: Float, far: Float) -> simd_float4x4 {
        simd_float4x4(columns: (
            SIMD4(2 / (right - left), 0, 0, 0),
            SIMD4(0, 2 / (top - bottom), 0, 0),
            SIMD4(0, 0, 1 / (far - near), 0),
            SIMD4((left + right) / (left - right), (top + bottom) / (bottom - top), far / (far - near), 1)
        ))
    }

    /// Transforms a point (w = 1), dividing by w.
    public func transformPoint(_ p: Vector3) -> Vector3 {
        let r = self * SIMD4(p.simd, 1)
        return Vector3(SIMD3(r.x, r.y, r.z) / r.w)
    }

    /// Transforms a direction (w = 0).
    public func transformDirection(_ d: Vector3) -> Vector3 {
        let r = self * SIMD4(d.simd, 0)
        return Vector3(r.x, r.y, r.z)
    }

    /// The matrix for transforming normals: inverse-transpose of the upper 3x3.
    /// Falls back to the plain 3x3 when the matrix is singular (e.g. zero scale).
    public var normalMatrix: simd_float4x4 {
        let m = simd_float3x3(SIMD3(columns.0.x, columns.0.y, columns.0.z),
                              SIMD3(columns.1.x, columns.1.y, columns.1.z),
                              SIMD3(columns.2.x, columns.2.y, columns.2.z))
        let n = abs(m.determinant) > 1e-12 ? m.inverse.transpose : m
        return simd_float4x4(columns: (SIMD4(n.columns.0, 0), SIMD4(n.columns.1, 0),
                                       SIMD4(n.columns.2, 0), SIMD4(0, 0, 0, 1)))
    }
}
