import CoreGraphics
import Foundation
import sand
import simd

/// World-space centre of a square on the board.
func squareCenter(_ square: Int) -> Vector3 {
    Vector3(Float(Squares.file(square)) - 3.5, 0, 3.5 - Float(Squares.rank(square)))
}

/// The square under a point on the board plane, if any.
func square(at point: Vector3) -> Int? {
    Squares.at(file: Int((point.x + 4).rounded(.down)), rank: Int((4 - point.z).rounded(.down)))
}

private func smoothstep(_ a: Float, _ b: Float, _ x: Float) -> Float {
    let t = min(max((x - a) / (b - a), 0), 1)
    return t * t * (3 - 2 * t)
}

private func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }

/// The entities that show one piece: a 3D model and a flat 2D glyph token.
@MainActor
final class PieceView {
    var piece: Piece
    let root: Entity
    let model: Entity
    let token: Entity

    private var from = Vector3.zero
    private var to = Vector3.zero
    private var progress: Float = 1
    private var hop: Float = 0
    private(set) var isDying = false
    private var deathProgress: Float = 0

    init(piece: Piece, square: Int, assets: ChessAssets) {
        self.piece = piece
        root = Entity(name: "\(piece.side.name) \(piece.kind)", transform: Transform(position: squareCenter(square)))
        model = Entity(name: "model")
        token = Entity(name: "token", transform: Transform(position: Vector3(0, 0.02, 0)))
        root.addChild(model)
        root.addChild(token)
        to = root.transform.position
        apply(piece, square: square, assets: assets)
    }

    func apply(_ piece: Piece, square: Int, assets: ChessAssets) {
        self.piece = piece
        model.renderable = Renderable(mesh: assets.pieceMeshes[piece.kind]!, material: assets.pieceMaterial(piece.side))
        // Pieces face the opponent; knights turn toward the centre so their profile shows.
        var yaw: Float = piece.side == .black ? .pi : 0
        if piece.kind == .knight {
            yaw += (Squares.file(square) < 4 ? -1 : 1) * (piece.side == .white ? 1 : -1) * 1.1
        }
        model.transform.rotation = Quaternion(axis: .up, angle: yaw)
        token.renderable = Renderable(mesh: assets.token,
                                      material: Material(texture: assets.glyphs[piece], isLit: false))
    }

    func move(to square: Int) {
        from = root.transform.position
        to = squareCenter(square)
        progress = 0
        hop = piece.kind == .knight ? 0.7 : 0.18
    }

    func capture() { isDying = true }

    /// Advances animation; returns false once a captured piece has finished disappearing.
    func update(delta: Float, viewBlend e: Float) -> Bool {
        if progress < 1 {
            progress = min(progress + delta / 0.28, 1)
            let t = smoothstep(0, 1, progress)
            var p = Vector3.lerp(from, to, t)
            p.y = sin(progress * .pi) * hop * e
            root.transform.position = p
        }
        var scale: Float = 1
        if isDying {
            deathProgress = min(deathProgress + delta / 0.25, 1)
            scale = 1 - smoothstep(0, 1, deathProgress)
        }
        // 3D models grow out of the board as the view tilts; glyph tokens fade out.
        let modelScale = smoothstep(0.1, 0.55, e) * scale * Self.modelSize
        model.transform.scale = Vector3(repeating: modelScale)
        model.renderable?.isVisible = modelScale > 0.001
        let tokenAlpha = (1 - smoothstep(0.15, 0.5, e)) * scale
        token.renderable?.material.color = Color.white.withAlpha(tokenAlpha)
        token.transform.scale = Vector3(repeating: 0.6 + 0.4 * scale)
        return !(isDying && deathProgress >= 1)
    }

    static let modelSize: Float = 1.12

    /// Height of the visible model, for picking.
    var pickHeight: Float {
        let heights: [PieceKind: Float] = [.pawn: 0.57, .knight: 0.78, .bishop: 0.88, .rook: 0.7, .queen: 1.0, .king: 1.06]
        return heights[piece.kind]! * model.transform.scale.y
    }
}

/// Saved game: the moves played, in UCI notation.
struct SavedGame: Codable {
    var moves: [String]
}

@MainActor
final class ChessController {
    static let savePath = "saves/chess.json"

    private var assets: ChessAssets!
    private var game = ChessGame()
    private var views: [Int: PieceView] = [:]
    private var dying: [PieceView] = []
    private var overlays: [Entity] = []
    private var markers: [Entity] = []
    private var selected: Int?

    // View: 0 = 2D bird's-eye, 1 = 3D orbit.
    private var blend: Float = 0
    private var targetBlend: Float = 0
    private var orbitYaw: Float = 0
    private var orbitPitch: Float = -0.95
    private var orbitDistance: Float = 15

    // Mouse gesture tracking.
    private var pressPosition: Vector2?
    private var isDragging = false

    func start(_ engine: Engine) {
        assets = ChessAssets()
        engine.renderSettings = RenderSettings(clearColor: Color(hex: 0x1C1D22),
                                               lightDirection: Vector3(-0.35, -1, -0.5),
                                               lightColor: Color(0.72, 0.7, 0.66),
                                               ambientColor: Color(0.36, 0.36, 0.4), shininess: 40)
        buildBoard(engine.state)
        if let saved = try? engine.disk.readJSON(SavedGame.self, from: Self.savePath) {
            for uci in saved.moves {
                guard let move = Move(uci: uci), game.play(move) else { break }
            }
        }
        rebuildPieces(engine.state)
        updateCamera(engine)
    }

    func stop(_ engine: Engine) {
        save(engine)
    }

    // MARK: Scene

    private func buildBoard(_ state: State) {
        let board = Entity(name: "Board")
        state.add(board)
        let frame = Entity(name: "Frame", transform: Transform(position: Vector3(0, -0.08, 0)))
        frame.renderable = Renderable(mesh: assets.frame, material: Material(color: ChessAssets.frameColor, specular: 0.2))
        board.addChild(frame)

        for sq in 0..<64 {
            var center = squareCenter(sq)
            center.y = -0.05
            let tile = Entity(name: Squares.name(sq), transform: Transform(position: center))
            let color = Squares.isLight(sq) ? ChessAssets.lightSquare : ChessAssets.darkSquare
            tile.renderable = Renderable(mesh: assets.square, material: Material(color: color, specular: 0.15))
            board.addChild(tile)

            var top = squareCenter(sq)
            top.y = 0.002
            let overlay = Entity(name: "overlay", transform: Transform(position: top))
            overlay.renderable = Renderable(mesh: assets.overlay, material: Material(color: .clear, isLit: false),
                                            isVisible: false)
            board.addChild(overlay)
            overlays.append(overlay)

            top.y = 0.004
            let marker = Entity(name: "marker", transform: Transform(position: top))
            marker.renderable = Renderable(mesh: assets.dot, material: Material(color: .clear, isLit: false),
                                           isVisible: false)
            board.addChild(marker)
            markers.append(marker)
        }

        // Coordinates on the frame.
        let labelColor = CGColor(srgbRed: 0.85, green: 0.78, blue: 0.66, alpha: 1)
        for i in 0..<8 {
            let file = Entity(name: "file", transform: Transform(position: Vector3(Float(i) - 3.5, 0.0, 4.3)))
            file.renderable = Renderable(mesh: assets.label, material: Material(
                texture: .text(String(Character(UnicodeScalar(UInt8(97 + i)))), color: labelColor), isLit: false))
            board.addChild(file)
            let rank = Entity(name: "rank", transform: Transform(position: Vector3(-4.3, 0.0, 3.5 - Float(i))))
            rank.renderable = Renderable(mesh: assets.label, material: Material(
                texture: .text(String(i + 1), color: labelColor), isLit: false))
            board.addChild(rank)
        }
    }

    /// Recreates every piece entity from the current position (no animation).
    private func rebuildPieces(_ state: State) {
        for view in views.values { state.remove(view.root) }
        for view in dying { state.remove(view.root) }
        views.removeAll()
        dying.removeAll()
        for sq in 0..<64 {
            guard let piece = game.position[sq] else { continue }
            let view = PieceView(piece: piece, square: sq, assets: assets)
            state.add(view.root)
            views[sq] = view
        }
    }

    // MARK: Moves

    private func play(_ move: Move, engine: Engine) {
        let before = game.position
        guard game.play(move) else { return }
        if let captured = before.capturedSquare(move), let victim = views.removeValue(forKey: captured) {
            victim.capture()
            dying.append(victim)
        }
        if let mover = views.removeValue(forKey: move.from) {
            mover.move(to: move.to)
            if let promotion = move.promotion {
                mover.apply(Piece(kind: promotion, side: mover.piece.side), square: move.to, assets: assets)
            }
            views[move.to] = mover
        }
        if let rook = before.castlingRookMove(move), let rookView = views.removeValue(forKey: rook.from) {
            rookView.move(to: rook.to)
            views[rook.to] = rookView
        }
        selected = nil
        save(engine)
    }

    private func save(_ engine: Engine) {
        try? engine.disk.writeJSON(SavedGame(moves: game.moves.map(\.uci)), to: Self.savePath)
    }

    private func click(_ square: Int, engine: Engine) {
        let position = game.position
        if let from = selected {
            let candidates = position.legalMoves(from: from).filter { $0.to == square }
            // Promotions default to a queen.
            if let move = candidates.first(where: { $0.promotion == nil || $0.promotion == .queen }) {
                play(move, engine: engine)
                return
            }
        }
        if let piece = position[square], piece.side == position.sideToMove, game.outcome == nil, selected != square {
            selected = square
        } else {
            selected = nil
        }
    }

    // MARK: Update

    func update(_ engine: Engine, time: Time) {
        let input = engine.input
        let dt = Float(time.delta == 0 ? 1.0 / engine.configuration.tickRate : time.delta)

        if input.wasPressed(Key("v")) || input.wasPressed(.space) || input.wasPressed(.tab) {
            targetBlend = targetBlend < 0.5 ? 1 : 0
            orbitYaw = remainder(orbitYaw, 2 * .pi)
        }
        if input.wasPressed(Key("u")) || input.wasPressed(.delete) {
            if game.undo() != nil {
                selected = nil
                rebuildPieces(engine.state)
                save(engine)
            }
        }
        if input.wasPressed(Key("n")) {
            game = ChessGame()
            selected = nil
            rebuildPieces(engine.state)
            save(engine)
        }
        if input.wasPressed(.escape) { selected = nil }

        handleMouse(engine)

        // Ease the view toward its target over ~0.9 s.
        let step = dt / 0.9
        blend = blend < targetBlend ? min(blend + step, targetBlend) : max(blend - step, targetBlend)
        let e = smoothstep(0, 1, blend)

        for view in views.values { _ = view.update(delta: dt, viewBlend: e) }
        dying = dying.filter { view in
            if view.update(delta: dt, viewBlend: e) { return true }
            engine.state.remove(view.root)
            return false
        }

        updateHighlights()
        updateCamera(engine)
        updateTitle(engine)
    }

    private func handleMouse(_ engine: Engine) {
        let input = engine.input
        let is3D = targetBlend > 0.5

        if input.wasPressed(MouseButton.left) || input.wasPressed(MouseButton.right) {
            pressPosition = input.mousePosition
            isDragging = false
        }
        if let press = pressPosition, input.isDown(MouseButton.left) || input.isDown(MouseButton.right) {
            if !isDragging, (input.mousePosition - press).length > 4 { isDragging = true }
            if isDragging, is3D {
                orbitYaw -= input.mouseDelta.x * 0.008
                orbitPitch = min(max(orbitPitch - input.mouseDelta.y * 0.006, -1.5), -0.2)
            }
        }
        if input.wasReleased(MouseButton.left) {
            if !isDragging, let sq = pick(engine) { click(sq, engine: engine) }
            pressPosition = nil
        }
        if input.wasReleased(MouseButton.right) { pressPosition = nil }

        if is3D {
            orbitDistance *= exp(-input.scrollDelta.y * 0.004) * (1 - input.magnification)
            orbitDistance = min(max(orbitDistance, 7), 28)
        }
    }

    /// The square under the mouse, preferring a piece standing in front of the board behind it.
    private func pick(_ engine: Engine) -> Int? {
        let ray = engine.camera.ray(throughNDC: engine.input.mouseNDC, aspect: engine.input.aspect)
        var best: (t: Float, square: Int)?
        if let hit = ray.intersect(horizontalPlaneAt: 0), let sq = square(at: hit) {
            best = ((hit - ray.origin).length, sq)
        }
        for (sq, view) in views {
            let center = squareCenter(sq)
            if let t = intersectCylinder(ray, center: center, radius: 0.32, height: view.pickHeight),
               t < (best?.t ?? .infinity) {
                best = (t, sq)
            }
        }
        return best?.square
    }

    /// Ray against a vertical capped cylinder standing on the board.
    private func intersectCylinder(_ ray: Ray, center: Vector3, radius: Float, height: Float) -> Float? {
        guard height > 0.01 else { return nil }
        var hits: [Float] = []
        let o = ray.origin - center, d = ray.direction
        let a = d.x * d.x + d.z * d.z
        if a > 1e-8 {
            let b = 2 * (o.x * d.x + o.z * d.z)
            let c = o.x * o.x + o.z * o.z - radius * radius
            let disc = b * b - 4 * a * c
            if disc >= 0 {
                let t = (-b - disc.squareRoot()) / (2 * a)
                let y = o.y + d.y * t
                if t > 0, y >= 0, y <= height { hits.append(t) }
            }
        }
        if abs(d.y) > 1e-8 {
            let t = (height - o.y) / d.y
            let p = o + d * t
            if t > 0, p.x * p.x + p.z * p.z <= radius * radius { hits.append(t) }
        }
        return hits.min()
    }

    private func updateHighlights() {
        let position = game.position
        var tint = [Color?](repeating: nil, count: 64)
        if let last = game.lastMove {
            tint[last.from] = Color(hex: 0xF2D85B, alpha: 0.42)
            tint[last.to] = Color(hex: 0xF2D85B, alpha: 0.5)
        }
        if position.isCheck, let king = position.kingSquare(of: position.sideToMove) {
            tint[king] = Color(hex: 0xE5413A, alpha: 0.6)
        }
        var targets = Set<Int>()
        if let selected {
            tint[selected] = Color(hex: 0x5DB3F0, alpha: 0.55)
            targets = Set(position.legalMoves(from: selected).map(\.to))
        }
        for sq in 0..<64 {
            overlays[sq].renderable?.isVisible = tint[sq] != nil
            if let color = tint[sq] { overlays[sq].renderable?.material.color = color }

            let marker = markers[sq]
            marker.renderable?.isVisible = targets.contains(sq)
            if targets.contains(sq) {
                let capture = position.isCapture(Move(from: selected!, to: sq))
                marker.renderable?.mesh = capture ? assets.ring : assets.dot
                marker.renderable?.material.color = Color(0.08, 0.08, 0.1, capture ? 0.4 : 0.32)
            }
        }
    }

    /// Positions the camera between a near-orthographic top-down view and a perspective orbit.
    ///
    /// The transition is a dolly zoom: the field of view widens from ~1° while the
    /// camera moves in to keep the board framed, so a flat bird's-eye view
    /// turns smoothly into a 3D perspective as it tilts.
    private func updateCamera(_ engine: Engine) {
        let e = smoothstep(0, 1, blend)
        let aspect = engine.input.aspect
        let orbitFov: Float = 38 * .pi / 180
        let fov = mix(1 * .pi / 180, orbitFov, e)
        let flatHalfHeight: Float = 5.0 / min(aspect, 1)
        let halfHeight = mix(flatHalfHeight, orbitDistance * tan(orbitFov / 2), e)
        let distance = halfHeight / tan(fov / 2)

        let pitch = mix(-.pi / 2, orbitPitch, e)
        let yaw = mix(0, orbitYaw, e)
        let rotation = Quaternion(axis: .up, angle: yaw) * Quaternion(axis: .unitX, angle: pitch)
        let target = Vector3(0, mix(0, 0.3, e), 0)

        engine.camera = Camera(position: target + rotation.rotate(Vector3(0, 0, distance)),
                               rotation: rotation, projection: .perspective(fovY: fov),
                               near: max(0.1, distance - 30), far: distance + 30)
    }

    private func updateTitle(_ engine: Engine) {
        let status: String
        if let outcome = game.outcome {
            status = outcome.description
        } else {
            let p = game.position
            status = "\(p.sideToMove.name) to move" + (p.isCheck ? " — check" : "")
        }
        let title = "sand chess — \(status)    ·    V: 2D/3D   U: undo   N: new game"
        if engine.title != title { engine.title = title }
    }
}
