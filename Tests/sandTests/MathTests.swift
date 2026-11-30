import Foundation
import Testing
@testable import sand

@Suite struct MathTests {
    @Test func vectorArithmetic() {
        let a = Vector3(1, 2, 3), b = Vector3(4, 5, 6)
        #expect(a + b == Vector3(5, 7, 9))
        #expect(b - a == Vector3(3, 3, 3))
        #expect(a * 2 == Vector3(2, 4, 6))
        #expect(a.dot(b) == 32)
        #expect(Vector3.unitX.cross(.unitY) == .unitZ)
        #expect(Vector2(3, 4).length == 5)
        #expect(Vector2.zero.normalized == .zero)
    }

    @Test func quaternionRotation() {
        let q = Quaternion(axis: .up, angle: .pi / 2)
        let r = q * Vector3.unitX
        #expect(r.distance(to: Vector3(0, 0, -1)) < 1e-6)
        #expect((q * q.inverse).isApproximatelyEqual(to: .identity))
        let half = Quaternion.slerp(.identity, q, 0.5)
        #expect(abs(half.angle - .pi / 4) < 1e-5)
    }

    @Test func eulerMatchesAxisAngle() {
        let yawOnly = Quaternion(pitch: 0, yaw: 0.7, roll: 0)
        #expect(yawOnly.isApproximatelyEqual(to: Quaternion(axis: .up, angle: 0.7)))
    }

    @Test func codableRoundTrip() throws {
        let t = Transform(position: Vector3(1, 2, 3), rotation: Quaternion(axis: .unitZ, angle: 1), scale: .one * 2)
        let data = try JSONEncoder().encode(t)
        #expect(try JSONDecoder().decode(Transform.self, from: data) == t)
        let v2 = try JSONDecoder().decode(Vector2.self, from: Data("[1.5, -2]".utf8))
        #expect(v2 == Vector2(1.5, -2))
    }
}
