import Foundation
import simd

/// One mesh vertex. Layout matches `Vertex` in the Metal shader (48-byte stride).
public struct Vertex: Hashable, Sendable {
    public var position: SIMD3<Float>
    public var normal: SIMD3<Float>
    public var uv: SIMD2<Float>

    public init(position: SIMD3<Float>, normal: SIMD3<Float>, uv: SIMD2<Float> = .zero) {
        self.position = position
        self.normal = normal
        self.uv = uv
    }
}

/// Immutable indexed triangle geometry. Uploaded to the GPU on first draw.
public final class Mesh: Sendable {
    public let vertices: [Vertex]
    public let indices: [UInt32]

    public init(vertices: [Vertex], indices: [UInt32]) {
        precondition(indices.allSatisfy { Int($0) < vertices.count }, "Mesh index out of range")
        self.vertices = vertices
        self.indices = indices
    }
}

/// Accumulates geometry, then produces a ``Mesh``.
public struct MeshBuilder: Sendable {
    public private(set) var vertices: [Vertex] = []
    public private(set) var indices: [UInt32] = []

    public init() {}

    /// Adds a vertex and returns its index.
    @discardableResult
    public mutating func add(_ vertex: Vertex) -> UInt32 {
        vertices.append(vertex)
        return UInt32(vertices.count - 1)
    }

    public mutating func triangle(_ a: UInt32, _ b: UInt32, _ c: UInt32) {
        indices += [a, b, c]
    }

    /// A flat quad from four corners in counter-clockwise order.
    public mutating func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>,
                              normal: SIMD3<Float>) {
        let i0 = add(Vertex(position: a, normal: normal, uv: SIMD2(0, 1)))
        let i1 = add(Vertex(position: b, normal: normal, uv: SIMD2(1, 1)))
        let i2 = add(Vertex(position: c, normal: normal, uv: SIMD2(1, 0)))
        let i3 = add(Vertex(position: d, normal: normal, uv: SIMD2(0, 0)))
        triangle(i0, i1, i2)
        triangle(i0, i2, i3)
    }

    /// Appends another mesh, transformed.
    public mutating func append(_ mesh: Mesh, transform: simd_float4x4 = .identity) {
        let base = UInt32(vertices.count)
        let n = transform.normalMatrix
        for v in mesh.vertices {
            let p = transform * SIMD4(v.position, 1)
            let nn = n * SIMD4(v.normal, 0)
            vertices.append(Vertex(position: SIMD3(p.x, p.y, p.z),
                                   normal: simd_normalize(SIMD3(nn.x, nn.y, nn.z)), uv: v.uv))
        }
        indices += mesh.indices.map { $0 + base }
    }

    public func build() -> Mesh { Mesh(vertices: vertices, indices: indices) }
}

// MARK: - Primitives

extension Mesh {
    /// An axis-aligned box centred on the origin.
    public static func box(size: Vector3) -> Mesh {
        let h = size.simd / 2
        var b = MeshBuilder()
        func p(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { SIMD3(x, y, z) * h }
        b.quad(p(-1, -1, 1), p(1, -1, 1), p(1, 1, 1), p(-1, 1, 1), normal: SIMD3(0, 0, 1))
        b.quad(p(1, -1, -1), p(-1, -1, -1), p(-1, 1, -1), p(1, 1, -1), normal: SIMD3(0, 0, -1))
        b.quad(p(1, -1, 1), p(1, -1, -1), p(1, 1, -1), p(1, 1, 1), normal: SIMD3(1, 0, 0))
        b.quad(p(-1, -1, -1), p(-1, -1, 1), p(-1, 1, 1), p(-1, 1, -1), normal: SIMD3(-1, 0, 0))
        b.quad(p(-1, 1, 1), p(1, 1, 1), p(1, 1, -1), p(-1, 1, -1), normal: SIMD3(0, 1, 0))
        b.quad(p(-1, -1, -1), p(1, -1, -1), p(1, -1, 1), p(-1, -1, 1), normal: SIMD3(0, -1, 0))
        return b.build()
    }

    /// A horizontal quad at y = 0 facing +Y. UV (0,0) is at the -X/-Z corner; `uvScale`
    /// repeats a texture that many times across each side.
    public static func plane(size: Vector2, uvScale: Vector2 = .one) -> Mesh {
        let w = size.x / 2, d = size.y / 2
        var b = MeshBuilder()
        let n = SIMD3<Float>(0, 1, 0)
        let u = uvScale.x, v = uvScale.y
        let i0 = b.add(Vertex(position: SIMD3(-w, 0, d), normal: n, uv: SIMD2(0, v)))
        let i1 = b.add(Vertex(position: SIMD3(w, 0, d), normal: n, uv: SIMD2(u, v)))
        let i2 = b.add(Vertex(position: SIMD3(w, 0, -d), normal: n, uv: SIMD2(u, 0)))
        let i3 = b.add(Vertex(position: SIMD3(-w, 0, -d), normal: n, uv: SIMD2(0, 0)))
        b.triangle(i0, i1, i2)
        b.triangle(i0, i2, i3)
        return b.build()
    }

    /// A capped cylinder standing on y = 0.
    public static func cylinder(radius: Float, height: Float, segments: Int = 32) -> Mesh {
        lathe([Vector2(0, 0), Vector2(radius, 0), Vector2(radius, height), Vector2(0, height)],
              segments: segments)
    }

    /// A UV sphere centred on the origin.
    public static func sphere(radius: Float, segments: Int = 32, rings: Int = 16) -> Mesh {
        let profile = (0...rings).map { i -> Vector2 in
            let a = -Float.pi / 2 + Float.pi * Float(i) / Float(rings)
            return Vector2(radius * cos(a), radius * sin(a))
        }
        return lathe(profile, segments: segments, smoothingAngle: .pi / 2)
    }

    /// Revolves a profile around the Y axis.
    ///
    /// Each profile point is `(radius, height)`. Start and end at radius 0 for a
    /// closed solid. Adjacent segments meeting at less than `smoothingAngle`
    /// share a normal (smooth); sharper corners stay crisp.
    public static func lathe(_ profile: [Vector2], segments: Int = 32,
                             smoothingAngle: Float = .pi / 4) -> Mesh {
        var points: [Vector2] = []
        for p in profile where points.last.map({ $0.distance(to: p) > 1e-6 }) ?? true {
            points.append(p)
        }
        guard points.count >= 2, segments >= 3 else { return MeshBuilder().build() }

        // Outward normal of each profile segment, in (radius, height) space.
        let normals = zip(points, points.dropFirst()).map { a, b -> Vector2 in
            let d = b - a
            return Vector2(d.y, -d.x).normalized
        }
        let cosLimit = cos(smoothingAngle)
        var builder = MeshBuilder()

        for i in normals.indices {
            let n = normals[i]
            let n0 = i > 0 && normals[i - 1].dot(n) >= cosLimit ? (normals[i - 1] + n).normalized : n
            let n1 = i < normals.count - 1 && normals[i + 1].dot(n) >= cosLimit ? (normals[i + 1] + n).normalized : n
            let p0 = points[i], p1 = points[i + 1]
            let base = UInt32(builder.vertices.count)
            for j in 0...segments {
                let u = Float(j) / Float(segments)
                let angle = u * 2 * .pi
                let c = cos(angle), s = sin(angle)
                builder.add(Vertex(position: SIMD3(p0.x * c, p0.y, p0.x * s),
                                   normal: SIMD3(n0.x * c, n0.y, n0.x * s), uv: SIMD2(u, 1)))
                builder.add(Vertex(position: SIMD3(p1.x * c, p1.y, p1.x * s),
                                   normal: SIMD3(n1.x * c, n1.y, n1.x * s), uv: SIMD2(u, 0)))
            }
            for j in 0..<UInt32(segments) {
                let a = base + j * 2, b = a + 1, c = a + 2, d = a + 3
                builder.triangle(a, c, b)
                builder.triangle(b, c, d)
            }
        }
        return builder.build()
    }
}

// MARK: - Extrusion

extension Mesh {
    /// Extrudes a simple polygon in the XY plane along Z, centred on z = 0.
    /// The outline may be concave but must not self-intersect.
    public static func extrude(_ outline: [Vector2], depth: Float) -> Mesh {
        var points = outline
        if let first = points.first, let last = points.last, first.distance(to: last) < 1e-6 { points.removeLast() }
        guard points.count >= 3 else { return MeshBuilder().build() }
        if signedArea(points) < 0 { points.reverse() } // make counter-clockwise

        let h = depth / 2
        var b = MeshBuilder()
        let triangles = triangulate(points)

        for (z, normal) in [(h, SIMD3<Float>(0, 0, 1)), (-h, SIMD3<Float>(0, 0, -1))] {
            let base = UInt32(b.vertices.count)
            for p in points { b.add(Vertex(position: SIMD3(p.x, p.y, z), normal: normal, uv: p.simd)) }
            for (i, j, k) in triangles {
                if z > 0 { b.triangle(base + i, base + j, base + k) } else { b.triangle(base + i, base + k, base + j) }
            }
        }
        for i in points.indices {
            let a = points[i], c = points[(i + 1) % points.count]
            let edge = (c - a).normalized
            let normal = SIMD3(edge.y, -edge.x, 0) // outward for a counter-clockwise outline
            b.quad(SIMD3(a.x, a.y, h), SIMD3(a.x, a.y, -h), SIMD3(c.x, c.y, -h), SIMD3(c.x, c.y, h), normal: normal)
        }
        return b.build()
    }

    static func signedArea(_ p: [Vector2]) -> Float {
        var area: Float = 0
        for i in p.indices {
            let a = p[i], b = p[(i + 1) % p.count]
            area += a.x * b.y - b.x * a.y
        }
        return area / 2
    }

    /// Ear-clipping triangulation of a counter-clockwise simple polygon.
    static func triangulate(_ p: [Vector2]) -> [(UInt32, UInt32, UInt32)] {
        func cross(_ o: Vector2, _ a: Vector2, _ b: Vector2) -> Float {
            (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
        }
        func inside(_ q: Vector2, _ a: Vector2, _ b: Vector2, _ c: Vector2) -> Bool {
            cross(a, b, q) >= 0 && cross(b, c, q) >= 0 && cross(c, a, q) >= 0
        }
        var remaining = Array(p.indices)
        var result: [(UInt32, UInt32, UInt32)] = []
        var guardCount = 0
        while remaining.count > 3, guardCount < p.count * p.count {
            guardCount += 1
            var clipped = false
            for i in remaining.indices {
                let ia = remaining[(i + remaining.count - 1) % remaining.count]
                let ib = remaining[i]
                let ic = remaining[(i + 1) % remaining.count]
                let a = p[ia], b = p[ib], c = p[ic]
                guard cross(a, b, c) > 1e-9 else { continue } // reflex or degenerate
                let blocked = remaining.contains { j in
                    j != ia && j != ib && j != ic && inside(p[j], a, b, c)
                }
                if blocked { continue }
                result.append((UInt32(ia), UInt32(ib), UInt32(ic)))
                remaining.remove(at: i)
                clipped = true
                break
            }
            if !clipped { break } // not simple; give up on the rest
        }
        if remaining.count == 3 {
            result.append((UInt32(remaining[0]), UInt32(remaining[1]), UInt32(remaining[2])))
        }
        return result
    }
}
