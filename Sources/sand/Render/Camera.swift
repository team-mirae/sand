import simd

/// A viewpoint. Looks down its local -Z with +Y up.
public struct Camera: Sendable {
    public enum Projection: Sendable, Hashable {
        /// Vertical field of view in radians.
        case perspective(fovY: Float)
        /// Visible height in world units.
        case orthographic(height: Float)
    }

    public var position: Vector3
    public var rotation: Quaternion
    public var projection: Projection
    public var near: Float
    public var far: Float

    public init(position: Vector3 = Vector3(0, 0, 10), rotation: Quaternion = .identity,
                projection: Projection = .perspective(fovY: .pi / 3), near: Float = 0.1, far: Float = 1000) {
        self.position = position
        self.rotation = rotation
        self.projection = projection
        self.near = near
        self.far = far
    }

    public var forward: Vector3 { rotation.rotate(.forward) }
    public var up: Vector3 { rotation.rotate(.up) }
    public var right: Vector3 { rotation.rotate(.right) }

    /// Turns the camera to face `target`.
    public mutating func look(at target: Vector3, up: Vector3 = .up) {
        let f = (target - position).normalized
        var r = f.cross(up).normalized
        if r.lengthSquared == 0 { r = f.cross(.unitZ).normalized } // looking straight along `up`
        let u = r.cross(f)
        rotation = Quaternion(simd_quatf(simd_float3x3(r.simd, u.simd, -f.simd))).normalized
    }

    public var viewMatrix: simd_float4x4 {
        rotation.inverse.matrix * simd_float4x4(translation: -position)
    }

    public func projectionMatrix(aspect: Float) -> simd_float4x4 {
        switch projection {
        case .perspective(let fovY):
            return .perspective(fovY: fovY, aspect: aspect, near: near, far: far)
        case .orthographic(let height):
            let h = height / 2, w = h * aspect
            return .orthographic(left: -w, right: w, bottom: -h, top: h, near: near, far: far)
        }
    }

    public func viewProjection(aspect: Float) -> simd_float4x4 {
        projectionMatrix(aspect: aspect) * viewMatrix
    }

    /// Projects a world point to normalized device coordinates (x, y in -1...1, +Y up;
    /// z is reversed depth, 1 at the near plane).
    /// Returns nil for points behind the camera.
    public func project(_ point: Vector3, aspect: Float) -> Vector3? {
        let clip = viewProjection(aspect: aspect) * SIMD4(point.simd, 1)
        guard clip.w > 1e-6 else { return nil }
        return Vector3(clip.x / clip.w, clip.y / clip.w, clip.z / clip.w)
    }

    /// The world-space ray through a point in normalized device coordinates (-1...1, +Y up).
    public func ray(throughNDC ndc: Vector2, aspect: Float) -> Ray {
        let inv = viewProjection(aspect: aspect).inverse
        // Reversed depth: 1 is the near plane, 0 the far plane.
        let nearPoint = inv.transformPoint(Vector3(ndc.x, ndc.y, 1))
        let farPoint = inv.transformPoint(Vector3(ndc.x, ndc.y, 0))
        return Ray(origin: nearPoint, direction: farPoint - nearPoint)
    }
}
