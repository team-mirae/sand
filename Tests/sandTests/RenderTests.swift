import Testing
import simd
@testable import sand

@Suite struct RenderTests {
    @Test func cameraRayThroughCentreHitsLookTarget() {
        var camera = Camera(position: Vector3(3, 8, 6))
        camera.look(at: .zero)
        let ray = camera.ray(throughNDC: .zero, aspect: 1.5)
        let hit = ray.intersect(horizontalPlaneAt: 0)
        #expect(hit.map { $0.distance(to: .zero) < 1e-3 } == true)
    }

    @Test func straightDownCameraKeepsMinusZUp() {
        let camera = Camera(position: Vector3(0, 10, 0), rotation: Quaternion(axis: .unitX, angle: -.pi / 2))
        #expect(camera.forward.distance(to: Vector3(0, -1, 0)) < 1e-5)
        #expect(camera.up.distance(to: Vector3(0, 0, -1)) < 1e-5)
        // Top of the screen is -Z.
        let top = camera.ray(throughNDC: Vector2(0, 0.5), aspect: 1).intersect(horizontalPlaneAt: 0)!
        #expect(top.z < 0)
    }

    @Test func perspectiveDepthRange() {
        let p = simd_float4x4.perspective(fovY: 1, aspect: 1, near: 1, far: 10)
        // Reversed-Z: near plane at depth 1, far plane at 0.
        #expect(abs(p.transformPoint(Vector3(0, 0, -1)).z - 1) < 1e-5)
        #expect(abs(p.transformPoint(Vector3(0, 0, -10)).z) < 1e-5)
        let o = simd_float4x4.orthographic(left: -1, right: 1, bottom: -1, top: 1, near: 1, far: 10)
        #expect(abs(o.transformPoint(Vector3(0, 0, -1)).z - 1) < 1e-5)
        #expect(abs(o.transformPoint(Vector3(0, 0, -10)).z) < 1e-5)
    }

    @Test func concavePolygonTriangulates() {
        let l = [Vector2(0, 0), Vector2(2, 0), Vector2(2, 1), Vector2(1, 1), Vector2(1, 2), Vector2(0, 2)]
        let triangles = Mesh.triangulate(l)
        #expect(triangles.count == l.count - 2)
        let area = triangles.reduce(Float(0)) { sum, t in
            sum + abs(Mesh.signedArea([l[Int(t.0)], l[Int(t.1)], l[Int(t.2)]]))
        }
        #expect(abs(area - 3) < 1e-5)
        // Clockwise input works too.
        #expect(Mesh.extrude(l.reversed(), depth: 1).indices.count == (4 * 2 + 6 * 2) * 3)
    }

    @Test func latheClosesSolid() {
        let mesh = Mesh.cylinder(radius: 1, height: 2, segments: 8)
        #expect(mesh.indices.count == 3 * 8 * 2 * 3)
        #expect(mesh.vertices.allSatisfy { simd_length($0.normal) > 0.99 })
    }
}
