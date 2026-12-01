/// A half-line from `origin` along unit `direction`.
public struct Ray: Hashable, Sendable {
    public var origin: Vector3
    public var direction: Vector3

    public init(origin: Vector3, direction: Vector3) {
        self.origin = origin
        self.direction = direction.normalized
    }

    public func point(at t: Float) -> Vector3 { origin + direction * t }

    /// Distance along the ray to the plane `dot(normal, p) == distance`, or nil if parallel or behind.
    public func intersect(planeNormal normal: Vector3, distance: Float) -> Float? {
        let denom = normal.dot(direction)
        guard abs(denom) > 1e-8 else { return nil }
        let t = (distance - normal.dot(origin)) / denom
        return t >= 0 ? t : nil
    }

    /// Where the ray hits the horizontal plane at height `y`, if it does.
    public func intersect(horizontalPlaneAt y: Float) -> Vector3? {
        intersect(planeNormal: .up, distance: y).map(point(at:))
    }
}
