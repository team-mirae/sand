import CoreGraphics
import Foundation
import sand
import simd

/// Meshes, textures and materials for the chess set, built once at startup.
@MainActor
final class ChessAssets {
    let pieceMeshes: [PieceKind: Mesh]
    let glyphs: [Piece: Texture]
    let square = Mesh.box(size: Vector3(1, 0.1, 1))
    let frame = Mesh.box(size: Vector3(9.2, 0.14, 9.2))
    let overlay = Mesh.plane(size: Vector2(1, 1))
    let token = Mesh.plane(size: Vector2(0.94, 0.94))
    let label = Mesh.plane(size: Vector2(0.34, 0.34))
    let dot = Mesh.cylinder(radius: 0.15, height: 0.004, segments: 32)
    let ring = Mesh.lathe([Vector2(0.39, 0), Vector2(0.47, 0), Vector2(0.47, 0.004),
                           Vector2(0.39, 0.004), Vector2(0.39, 0)], segments: 48)

    static let lightSquare = Color(hex: 0xE9D5B0)
    static let darkSquare = Color(hex: 0xA7774E)
    static let frameColor = Color(hex: 0x3F2A1D)
    static let ivory = Color(hex: 0xDCCFB6)
    static let ebony = Color(hex: 0x2A2522)

    init() {
        pieceMeshes = Dictionary(uniqueKeysWithValues: PieceKind.allCases.map { ($0, Self.mesh(for: $0)) })
        var glyphs: [Piece: Texture] = [:]
        for kind in PieceKind.allCases {
            for side in [Side.white, .black] {
                glyphs[Piece(kind: kind, side: side)] = Self.glyph(kind, side)
            }
        }
        self.glyphs = glyphs
    }

    func pieceMaterial(_ side: Side) -> Material {
        Material(color: side == .white ? Self.ivory : Self.ebony, specular: side == .white ? 0.25 : 0.55)
    }

    // MARK: Glyphs (2D view)

    private static let filledGlyphs: [PieceKind: String] = [
        .king: "♚", .queen: "♛", .rook: "♜", .bishop: "♝", .knight: "♞", .pawn: "♟",
    ]
    private static let outlineGlyphs: [PieceKind: String] = [
        .king: "♔", .queen: "♕", .rook: "♖", .bishop: "♗", .knight: "♘", .pawn: "♙",
    ]

    /// A Staunton-style glyph: white pieces are filled white with a dark outline, black pieces solid dark.
    static func glyph(_ kind: PieceKind, _ side: Side) -> Texture {
        let size = 256
        return Texture(width: size, height: size) { context in
            let font = "Apple Symbols"
            let dark = CGColor(srgbRed: 0.1, green: 0.09, blue: 0.08, alpha: 1)
            let light = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
            context.setShadow(offset: CGSize(width: 0, height: -4), blur: 8,
                              color: CGColor(gray: 0, alpha: 0.35))
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            Texture.drawCentered(filledGlyphs[kind]!, in: context, size: size, fontName: font,
                                 fontScale: 0.92, color: side == .white ? light : dark)
            if side == .white {
                Texture.drawCentered(outlineGlyphs[kind]!, in: context, size: size, fontName: font,
                                     fontScale: 0.92, color: dark)
            }
            context.endTransparencyLayer()
        }
    }

    // MARK: Piece meshes (3D view)

    private static func arc(center: Vector2, radius: Float, from a0: Float, to a1: Float, steps: Int = 12) -> [Vector2] {
        (0...steps).map { i in
            let a = a0 + (a1 - a0) * Float(i) / Float(steps)
            return Vector2(center.x + radius * cos(a), center.y + radius * sin(a))
        }
    }

    private static func base(radius r: Float) -> [Vector2] {
        [Vector2(0, 0), Vector2(r, 0), Vector2(r, 0.045), Vector2(r - 0.02, 0.06),
         Vector2(r - 0.02, 0.085), Vector2(r - 0.06, 0.11), Vector2(r - 0.09, 0.13)]
    }

    private static func transform(_ t: Vector3, rotateX: Float = 0, rotateY: Float = 0) -> simd_float4x4 {
        simd_float4x4(translation: t,
                      rotation: Quaternion(axis: .up, angle: rotateY) * Quaternion(axis: .unitX, angle: rotateX),
                      scale: .one)
    }

    static func mesh(for kind: PieceKind) -> Mesh {
        var b = MeshBuilder()
        switch kind {
        case .pawn:
            var p = base(radius: 0.29)
            p += [Vector2(0.13, 0.30), Vector2(0.17, 0.32), Vector2(0.17, 0.345), Vector2(0.09, 0.36)]
            p += arc(center: Vector2(0, 0.45), radius: 0.115, from: -1.0, to: .pi / 2)
            b.append(.lathe(p))

        case .rook:
            var p = base(radius: 0.31)
            p += [Vector2(0.19, 0.5), Vector2(0.245, 0.52), Vector2(0.245, 0.62),
                  Vector2(0.17, 0.62), Vector2(0.17, 0.58), Vector2(0, 0.58)]
            b.append(.lathe(p))
            let merlon = Mesh.box(size: Vector3(0.1, 0.08, 0.075))
            for i in 0..<6 {
                let a = Float(i) / 6 * 2 * .pi
                b.append(merlon, transform: transform(Vector3(0.205 * cos(a), 0.655, 0.205 * sin(a)), rotateY: -a))
            }

        case .knight:
            b.append(.lathe(base(radius: 0.3) + [Vector2(0.21, 0.17), Vector2(0, 0.17)]))
            // Side silhouette of a horse's head, (forward, up); extruded across X.
            let silhouette: [Vector2] = [
                Vector2(-0.19, 0.16), Vector2(0.19, 0.16), Vector2(0.17, 0.28), Vector2(0.09, 0.40),
                Vector2(0.19, 0.48), Vector2(0.29, 0.50), Vector2(0.33, 0.56), Vector2(0.31, 0.63),
                Vector2(0.20, 0.71), Vector2(0.10, 0.77), Vector2(0.07, 0.86), Vector2(0.02, 0.80),
                Vector2(-0.03, 0.87), Vector2(-0.08, 0.77), Vector2(-0.15, 0.63), Vector2(-0.21, 0.44),
                Vector2(-0.23, 0.27),
            ]
            // Rotate so +X of the outline points toward -Z (the opponent).
            b.append(.extrude(silhouette, depth: 0.19), transform: transform(.zero, rotateY: .pi / 2))
            // Eyes.
            for x: Float in [-0.097, 0.097] {
                b.append(.sphere(radius: 0.022, segments: 10, rings: 5), transform: transform(Vector3(x, 0.66, -0.15)))
            }

        case .bishop:
            var p = base(radius: 0.3)
            p += [Vector2(0.12, 0.47), Vector2(0.18, 0.49), Vector2(0.18, 0.515), Vector2(0.1, 0.53)]
            p += [Vector2(0.135, 0.6), Vector2(0.14, 0.66), Vector2(0.12, 0.72), Vector2(0.075, 0.78), Vector2(0.03, 0.8)]
            p += arc(center: Vector2(0, 0.835), radius: 0.045, from: -1.2, to: .pi / 2, steps: 8)
            b.append(.lathe(p))

        case .queen:
            var p = base(radius: 0.32)
            p += [Vector2(0.13, 0.6), Vector2(0.2, 0.63), Vector2(0.2, 0.66), Vector2(0.13, 0.68)]
            p += [Vector2(0.21, 0.85), Vector2(0.17, 0.87), Vector2(0.1, 0.89), Vector2(0, 0.9)]
            b.append(.lathe(p))
            let ball = Mesh.sphere(radius: 0.035, segments: 12, rings: 6)
            for i in 0..<9 {
                let a = Float(i) / 9 * 2 * .pi
                b.append(ball, transform: transform(Vector3(0.195 * cos(a), 0.875, 0.195 * sin(a))))
            }
            b.append(.sphere(radius: 0.06, segments: 16, rings: 8), transform: transform(Vector3(0, 0.95, 0)))

        case .king:
            var p = base(radius: 0.32)
            p += [Vector2(0.14, 0.64), Vector2(0.21, 0.67), Vector2(0.21, 0.7), Vector2(0.14, 0.72)]
            p += [Vector2(0.2, 0.86), Vector2(0.17, 0.88), Vector2(0.1, 0.92), Vector2(0, 0.93)]
            b.append(.lathe(p))
            b.append(.box(size: Vector3(0.055, 0.2, 0.055)), transform: transform(Vector3(0, 1.0, 0)))
            b.append(.box(size: Vector3(0.16, 0.055, 0.055)), transform: transform(Vector3(0, 1.03, 0)))
        }
        return b.build()
    }
}
