import Testing
@testable import sandbox

@Suite struct ChessTests {
    @Test func fenRoundTrip() {
        let fen = "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1"
        #expect(Position(fen: fen)?.fen == fen)
        #expect(Position.start.fen == Position.startFEN)
    }

    // Reference counts from https://www.chessprogramming.org/Perft_Results
    @Test func perftStart() {
        #expect(Position.start.perft(1) == 20)
        #expect(Position.start.perft(2) == 400)
        #expect(Position.start.perft(3) == 8902)
    }

    @Test func perftKiwipete() throws {
        let p = try #require(Position(fen: "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1"))
        #expect(p.perft(1) == 48)
        #expect(p.perft(2) == 2039)
    }

    @Test func perftEndgameAndPromotions() throws {
        let p3 = try #require(Position(fen: "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1"))
        #expect(p3.perft(3) == 2812)
        let p4 = try #require(Position(fen: "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1"))
        #expect(p4.perft(2) == 264)
        let p5 = try #require(Position(fen: "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8"))
        #expect(p5.perft(2) == 1486)
    }

    @Test func foolsMate() {
        var game = ChessGame()
        for uci in ["f2f3", "e7e5", "g2g4", "d8h4"] {
            let played = game.play(Move(uci: uci)!)
            #expect(played)
        }
        #expect(game.outcome == .checkmate(winner: .black))
        let afterMate = game.play(Move(uci: "a2a3")!)
        #expect(!afterMate)
        game.undo()
        #expect(game.outcome == nil)
    }

    @Test func specialMoves() throws {
        var game = ChessGame()
        for uci in ["e2e4", "a7a6", "e4e5", "d7d5"] { game.play(Move(uci: uci)!) }
        let ep = Move(uci: "e5d6")!
        #expect(game.position.capturedSquare(ep) == Squares.parse("d5"))
        let played = game.play(ep)
        #expect(played)
        #expect(game.position[Squares.parse("d5")!] == nil)

        let castle = try #require(Position(fen: "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1"))
        let after = castle.applying(Move(uci: "e1g1")!)
        #expect(after[Squares.parse("f1")!] == Piece(kind: .rook, side: .white))
        #expect(!after.castling.contains(.whiteKingside) && after.castling.contains(.blackQueenside))
    }

    @Test func insufficientMaterialAndRepetition() {
        #expect(Position(fen: "8/8/4k3/8/8/2B5/4K3/8 w - - 0 1")!.hasInsufficientMaterial)
        var game = ChessGame()
        for _ in 0..<2 {
            for uci in ["g1f3", "g8f6", "f3g1", "f6g8"] { game.play(Move(uci: uci)!) }
        }
        #expect(game.outcome == .threefoldRepetition)
    }
}
