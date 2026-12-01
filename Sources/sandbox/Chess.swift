// Chess rules: board representation, legal move generation and game outcome.
// Squares are 0...63 with a1 = 0, b1 = 1, ..., h8 = 63.

enum Side: Int, Hashable, Codable {
    case white, black

    var opposite: Side { self == .white ? .black : .white }
    var name: String { self == .white ? "White" : "Black" }
    /// Rank direction pawns move in.
    var forward: Int { self == .white ? 1 : -1 }
}

enum PieceKind: Int, Hashable, CaseIterable, Codable {
    case pawn, knight, bishop, rook, queen, king

    var fenLetter: Character { Array("pnbrqk")[rawValue] }
}

struct Piece: Hashable, Codable {
    var kind: PieceKind
    var side: Side

    var fenLetter: Character {
        side == .white ? Character(kind.fenLetter.uppercased()) : kind.fenLetter
    }
}

enum Squares {
    static func file(_ square: Int) -> Int { square & 7 }
    static func rank(_ square: Int) -> Int { square >> 3 }
    static func at(file: Int, rank: Int) -> Int? {
        (0..<8).contains(file) && (0..<8).contains(rank) ? rank * 8 + file : nil
    }
    static func name(_ square: Int) -> String {
        "\(Character(UnicodeScalar(UInt8(97 + file(square)))))\(rank(square) + 1)"
    }
    static func parse(_ name: Substring) -> Int? {
        let chars = Array(name.utf8)
        guard chars.count == 2 else { return nil }
        return at(file: Int(chars[0]) - 97, rank: Int(chars[1]) - 49)
    }
    /// Whether a square is a light square.
    static func isLight(_ square: Int) -> Bool { (file(square) + rank(square)) % 2 == 1 }
}

struct Move: Hashable, Codable, CustomStringConvertible {
    var from: Int
    var to: Int
    var promotion: PieceKind?

    /// Long algebraic (UCI) notation, e.g. "e2e4" or "e7e8q".
    var uci: String {
        Squares.name(from) + Squares.name(to) + (promotion.map { String($0.fenLetter) } ?? "")
    }

    init(from: Int, to: Int, promotion: PieceKind? = nil) {
        self.from = from
        self.to = to
        self.promotion = promotion
    }

    init?(uci: String) {
        guard uci.count == 4 || uci.count == 5,
              let from = Squares.parse(uci.prefix(2)),
              let to = Squares.parse(uci.dropFirst(2).prefix(2)) else { return nil }
        var promotion: PieceKind?
        if uci.count == 5 {
            guard let kind = PieceKind.allCases.first(where: { $0.fenLetter == uci.last }) else { return nil }
            promotion = kind
        }
        self.init(from: from, to: to, promotion: promotion)
    }

    var description: String { uci }
}

struct CastlingRights: OptionSet, Hashable {
    let rawValue: UInt8
    static let whiteKingside = CastlingRights(rawValue: 1)
    static let whiteQueenside = CastlingRights(rawValue: 2)
    static let blackKingside = CastlingRights(rawValue: 4)
    static let blackQueenside = CastlingRights(rawValue: 8)
    static let all: CastlingRights = [.whiteKingside, .whiteQueenside, .blackKingside, .blackQueenside]
}

private let knightOffsets = [(1, 2), (2, 1), (2, -1), (1, -2), (-1, -2), (-2, -1), (-2, 1), (-1, 2)]
private let kingOffsets = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]
private let rookDirections = [(1, 0), (-1, 0), (0, 1), (0, -1)]
private let bishopDirections = [(1, 1), (1, -1), (-1, 1), (-1, -1)]

struct Position: Hashable {
    var board: [Piece?] = Array(repeating: nil, count: 64)
    var sideToMove: Side = .white
    var castling: CastlingRights = []
    var enPassant: Int?
    var halfmoveClock = 0
    var fullmoveNumber = 1

    static let startFEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
    static let start = Position(fen: startFEN)!

    subscript(square: Int) -> Piece? {
        get { board[square] }
        set { board[square] = newValue }
    }

    // MARK: FEN

    init?(fen: String) {
        let fields = fen.split(separator: " ")
        guard fields.count >= 4 else { return nil }
        let ranks = fields[0].split(separator: "/")
        guard ranks.count == 8 else { return nil }
        for (i, rankText) in ranks.enumerated() {
            let rank = 7 - i
            var file = 0
            for c in rankText {
                if let n = c.wholeNumberValue {
                    file += n
                } else {
                    guard let kind = PieceKind.allCases.first(where: { $0.fenLetter == Character(c.lowercased()) }),
                          let square = Squares.at(file: file, rank: rank) else { return nil }
                    board[square] = Piece(kind: kind, side: c.isUppercase ? .white : .black)
                    file += 1
                }
            }
            guard file == 8 else { return nil }
        }
        switch fields[1] {
        case "w": sideToMove = .white
        case "b": sideToMove = .black
        default: return nil
        }
        for c in fields[2] {
            switch c {
            case "K": castling.insert(.whiteKingside)
            case "Q": castling.insert(.whiteQueenside)
            case "k": castling.insert(.blackKingside)
            case "q": castling.insert(.blackQueenside)
            case "-": break
            default: return nil
            }
        }
        enPassant = fields[3] == "-" ? nil : Squares.parse(fields[3])
        if fields.count >= 6 {
            halfmoveClock = Int(fields[4]) ?? 0
            fullmoveNumber = Int(fields[5]) ?? 1
        }
    }

    var fen: String {
        var rows: [String] = []
        for rank in (0..<8).reversed() {
            var row = "", empty = 0
            for file in 0..<8 {
                if let piece = board[rank * 8 + file] {
                    if empty > 0 { row += String(empty); empty = 0 }
                    row.append(piece.fenLetter)
                } else {
                    empty += 1
                }
            }
            if empty > 0 { row += String(empty) }
            rows.append(row)
        }
        var rights = ""
        if castling.contains(.whiteKingside) { rights += "K" }
        if castling.contains(.whiteQueenside) { rights += "Q" }
        if castling.contains(.blackKingside) { rights += "k" }
        if castling.contains(.blackQueenside) { rights += "q" }
        return [rows.joined(separator: "/"), sideToMove == .white ? "w" : "b", rights.isEmpty ? "-" : rights,
                enPassant.map(Squares.name) ?? "-", String(halfmoveClock), String(fullmoveNumber)]
            .joined(separator: " ")
    }

    /// Identifies a position for repetition (ignores move counters).
    var repetitionKey: String { fen.split(separator: " ").prefix(4).joined(separator: " ") }

    // MARK: Attacks

    func kingSquare(of side: Side) -> Int? {
        board.firstIndex { $0 == Piece(kind: .king, side: side) }
    }

    func isInCheck(_ side: Side) -> Bool {
        guard let king = kingSquare(of: side) else { return false }
        return isAttacked(king, by: side.opposite)
    }

    var isCheck: Bool { isInCheck(sideToMove) }

    /// Whether any piece of `side` attacks `square`.
    func isAttacked(_ square: Int, by side: Side) -> Bool {
        let f = Squares.file(square), r = Squares.rank(square)
        func has(_ df: Int, _ dr: Int, _ kinds: PieceKind...) -> Bool {
            guard let s = Squares.at(file: f + df, rank: r + dr), let p = board[s], p.side == side else { return false }
            return kinds.contains(p.kind)
        }
        // Pawns attack diagonally forward, so look backward from the target.
        if has(-1, -side.forward, .pawn) || has(1, -side.forward, .pawn) { return true }
        if knightOffsets.contains(where: { has($0.0, $0.1, .knight) }) { return true }
        if kingOffsets.contains(where: { has($0.0, $0.1, .king) }) { return true }
        func slides(_ directions: [(Int, Int)], _ kinds: [PieceKind]) -> Bool {
            for (df, dr) in directions {
                var s = Squares.at(file: f + df, rank: r + dr)
                var step = 1
                while let current = s {
                    if let p = board[current] {
                        if p.side == side && kinds.contains(p.kind) { return true }
                        break
                    }
                    step += 1
                    s = Squares.at(file: f + df * step, rank: r + dr * step)
                }
            }
            return false
        }
        return slides(rookDirections, [.rook, .queen]) || slides(bishopDirections, [.bishop, .queen])
    }

    // MARK: Move generation

    func pseudoLegalMoves() -> [Move] {
        var moves: [Move] = []
        moves.reserveCapacity(48)
        let us = sideToMove
        for from in 0..<64 {
            guard let piece = board[from], piece.side == us else { continue }
            let f = Squares.file(from), r = Squares.rank(from)

            func target(_ df: Int, _ dr: Int) -> Int? { Squares.at(file: f + df, rank: r + dr) }
            func addStep(_ df: Int, _ dr: Int) {
                guard let to = target(df, dr), board[to]?.side != us else { return }
                moves.append(Move(from: from, to: to))
            }
            func addSlides(_ directions: [(Int, Int)]) {
                for (df, dr) in directions {
                    var step = 1
                    while let to = target(df * step, dr * step) {
                        if let p = board[to] {
                            if p.side != us { moves.append(Move(from: from, to: to)) }
                            break
                        }
                        moves.append(Move(from: from, to: to))
                        step += 1
                    }
                }
            }

            switch piece.kind {
            case .pawn:
                let dir = us.forward
                let promotionRank = us == .white ? 7 : 0
                func addPawn(to: Int) {
                    if Squares.rank(to) == promotionRank {
                        for kind in [PieceKind.queen, .rook, .bishop, .knight] {
                            moves.append(Move(from: from, to: to, promotion: kind))
                        }
                    } else {
                        moves.append(Move(from: from, to: to))
                    }
                }
                if let one = target(0, dir), board[one] == nil {
                    addPawn(to: one)
                    let startRank = us == .white ? 1 : 6
                    if r == startRank, let two = target(0, 2 * dir), board[two] == nil {
                        moves.append(Move(from: from, to: two))
                    }
                }
                for df in [-1, 1] {
                    guard let to = target(df, dir) else { continue }
                    if let p = board[to], p.side != us {
                        addPawn(to: to)
                    } else if to == enPassant {
                        moves.append(Move(from: from, to: to))
                    }
                }
            case .knight:
                for (df, dr) in knightOffsets { addStep(df, dr) }
            case .bishop:
                addSlides(bishopDirections)
            case .rook:
                addSlides(rookDirections)
            case .queen:
                addSlides(rookDirections + bishopDirections)
            case .king:
                for (df, dr) in kingOffsets { addStep(df, dr) }
                addCastling(from: from, into: &moves)
            }
        }
        return moves
    }

    private func addCastling(from king: Int, into moves: inout [Move]) {
        let us = sideToMove, them = us.opposite
        let home = us == .white ? 4 : 60
        guard king == home, !isAttacked(home, by: them) else { return }
        let (kingside, queenside): (CastlingRights, CastlingRights) =
            us == .white ? (.whiteKingside, .whiteQueenside) : (.blackKingside, .blackQueenside)
        let rook = Piece(kind: .rook, side: us)
        if castling.contains(kingside), board[home + 3] == rook,
           board[home + 1] == nil, board[home + 2] == nil,
           !isAttacked(home + 1, by: them), !isAttacked(home + 2, by: them) {
            moves.append(Move(from: home, to: home + 2))
        }
        if castling.contains(queenside), board[home - 4] == rook,
           board[home - 1] == nil, board[home - 2] == nil, board[home - 3] == nil,
           !isAttacked(home - 1, by: them), !isAttacked(home - 2, by: them) {
            moves.append(Move(from: home, to: home - 2))
        }
    }

    func legalMoves() -> [Move] {
        pseudoLegalMoves().filter { !applying($0).isInCheck(sideToMove) }
    }

    func legalMoves(from square: Int) -> [Move] {
        legalMoves().filter { $0.from == square }
    }

    // MARK: Making moves

    /// Whether a move is a capture, including en passant.
    func isCapture(_ move: Move) -> Bool {
        board[move.to] != nil || (board[move.from]?.kind == .pawn && move.to == enPassant)
    }

    /// The square of the piece a move captures, if any.
    func capturedSquare(_ move: Move) -> Int? {
        if board[move.to] != nil { return move.to }
        if board[move.from]?.kind == .pawn, move.to == enPassant {
            return move.to - sideToMove.forward * 8
        }
        return nil
    }

    /// For castling moves, the rook's (from, to) squares.
    func castlingRookMove(_ move: Move) -> (from: Int, to: Int)? {
        guard board[move.from]?.kind == .king, abs(move.to - move.from) == 2 else { return nil }
        return move.to > move.from ? (move.from + 3, move.from + 1) : (move.from - 4, move.from - 1)
    }

    /// The position after `move`. Assumes the move is at least pseudo-legal.
    func applying(_ move: Move) -> Position {
        var next = self
        guard let piece = board[move.from] else { return next }
        let captured = capturedSquare(move)
        if let captured { next.board[captured] = nil }
        next.board[move.from] = nil
        next.board[move.to] = move.promotion.map { Piece(kind: $0, side: piece.side) } ?? piece
        if let rook = castlingRookMove(move) {
            next.board[rook.to] = next.board[rook.from]
            next.board[rook.from] = nil
        }

        if piece.kind == .king {
            next.castling.subtract(piece.side == .white ? [.whiteKingside, .whiteQueenside]
                                                        : [.blackKingside, .blackQueenside])
        }
        for square in [move.from, move.to] {
            switch square {
            case 0: next.castling.remove(.whiteQueenside)
            case 7: next.castling.remove(.whiteKingside)
            case 56: next.castling.remove(.blackQueenside)
            case 63: next.castling.remove(.blackKingside)
            default: break
            }
        }

        next.enPassant = piece.kind == .pawn && abs(move.to - move.from) == 16 ? (move.from + move.to) / 2 : nil
        next.halfmoveClock = piece.kind == .pawn || captured != nil ? 0 : halfmoveClock + 1
        if sideToMove == .black { next.fullmoveNumber += 1 }
        next.sideToMove = sideToMove.opposite
        return next
    }

    /// Neither side can possibly mate: bare kings, or a single minor piece.
    var hasInsufficientMaterial: Bool {
        var minors = 0
        for piece in board.compactMap({ $0 }) {
            switch piece.kind {
            case .king: continue
            case .knight, .bishop: minors += 1
            default: return false
            }
        }
        return minors <= 1
    }

    /// Counts leaf nodes of the legal move tree; the standard move-generator check.
    func perft(_ depth: Int) -> Int {
        guard depth > 0 else { return 1 }
        let moves = legalMoves()
        if depth == 1 { return moves.count }
        return moves.reduce(0) { $0 + applying($1).perft(depth - 1) }
    }
}

enum Outcome: Hashable {
    case checkmate(winner: Side)
    case stalemate
    case fiftyMoveRule
    case insufficientMaterial
    case threefoldRepetition

    var description: String {
        switch self {
        case .checkmate(let winner): "Checkmate — \(winner.name) wins"
        case .stalemate: "Draw by stalemate"
        case .fiftyMoveRule: "Draw by the fifty-move rule"
        case .insufficientMaterial: "Draw by insufficient material"
        case .threefoldRepetition: "Draw by threefold repetition"
        }
    }
}

/// A game in progress: the move list and every position reached.
struct ChessGame {
    private(set) var positions: [Position] = [.start]
    private(set) var moves: [Move] = []

    var position: Position { positions[positions.count - 1] }
    var lastMove: Move? { moves.last }

    var outcome: Outcome? {
        let p = position
        if p.legalMoves().isEmpty {
            return p.isCheck ? .checkmate(winner: p.sideToMove.opposite) : .stalemate
        }
        if p.halfmoveClock >= 100 { return .fiftyMoveRule }
        if p.hasInsufficientMaterial { return .insufficientMaterial }
        let key = p.repetitionKey
        if positions.lazy.filter({ $0.repetitionKey == key }).count >= 3 { return .threefoldRepetition }
        return nil
    }

    /// Plays a move if it is legal and the game is not over.
    @discardableResult
    mutating func play(_ move: Move) -> Bool {
        guard outcome == nil, position.legalMoves().contains(move) else { return false }
        positions.append(position.applying(move))
        moves.append(move)
        return true
    }

    @discardableResult
    mutating func undo() -> Move? {
        guard !moves.isEmpty else { return nil }
        positions.removeLast()
        return moves.removeLast()
    }
}
