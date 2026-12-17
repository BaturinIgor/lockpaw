import XCTest
import LockpawCore

final class LockTests: XCTestCase {
    func testTurnWrapsAndOpens() {
        let spec = LockSpec(ringCount: 2, steps: 8)
        var p = LockPuzzle(spec: spec, positions: [7, 2], par: 2, moveLimit: 5)
        XCTAssertFalse(p.isOpen)
        XCTAssertEqual(p.turn(ring: 0, by: 1), [1, 0])
        XCTAssertEqual(p.positions, [0, 2])
        p.turn(ring: 1, by: -2)
        XCTAssertTrue(p.isOpen)
        XCTAssertEqual(p.movesUsed, 2)
        XCTAssertEqual(p.stars, 3)
        XCTAssertNil(p.turn(ring: 0, by: 1), "an open lock does not turn")
    }

    func testFullTurnIsNotAMove() {
        var p = LockPuzzle(spec: LockSpec(ringCount: 1, steps: 8), positions: [3], par: 1, moveLimit: 3)
        XCTAssertNil(p.turn(ring: 0, by: 8))
        XCTAssertEqual(p.movesUsed, 0)
        p.turn(ring: 0, by: 13) // 13 % 8 = 5 → 3 + 5 = 0
        XCTAssertTrue(p.isOpen)
    }

    func testBeltAndGearLinks() {
        let spec = LockSpec(ringCount: 3, steps: 8, links: [Link(from: 0, to: 1, factor: 1), Link(from: 0, to: 2, factor: -1)])
        var p = LockPuzzle(spec: spec, positions: [1, 1, 1], par: 0, moveLimit: 9)
        XCTAssertEqual(p.turn(ring: 0, by: 2), [2, 2, -2])
        XCTAssertEqual(p.positions, [3, 3, 7])
        // Links do not run backwards.
        XCTAssertEqual(p.turn(ring: 1, by: 1), [0, 1, 0])
    }

    func testRustBlocksHandButFollowsLinks() {
        let spec = LockSpec(ringCount: 2, steps: 8, links: [Link(from: 0, to: 1, factor: 1)], rusted: [1])
        var p = LockPuzzle(spec: spec, positions: [1, 1], par: 1, moveLimit: 3)
        XCTAssertNil(p.turn(ring: 1, by: 1))
        p.turn(ring: 0, by: -1)
        XCTAssertTrue(p.isOpen)
        var q = LockPuzzle(spec: spec, positions: [0, 3], par: 3, moveLimit: 3)
        XCTAssertTrue(q.oil(1))
        XCTAssertFalse(q.oil(1))
        XCTAssertNotNil(q.turn(ring: 1, by: 5))
        XCTAssertTrue(q.isOpen)
    }

    func testOutOfMovesAndHourglass() {
        var p = LockPuzzle(spec: LockSpec(ringCount: 2, steps: 8), positions: [1, 1], par: 2, moveLimit: 1)
        p.turn(ring: 0, by: -1)
        XCTAssertTrue(p.isOutOfMoves)
        XCTAssertNil(p.turn(ring: 1, by: -1))
        p.addMoves(PlayerProgress.hourglassMoves)
        XCTAssertEqual(p.movesLeft, 5)
        p.turn(ring: 1, by: -1)
        XCTAssertTrue(p.isOpen)
        XCTAssertEqual(p.stars, 3 - 0, "2 moves at par 2")
    }

    func testRestartKeepsBudget() {
        var p = LockPuzzle(spec: LockSpec(ringCount: 2, steps: 8), positions: [1, 1], par: 2, moveLimit: 4)
        p.turn(ring: 0, by: 3)
        p.restart()
        XCTAssertEqual(p.positions, [1, 1])
        XCTAssertEqual(p.movesUsed, 0)
    }

    func testStars() {
        XCTAssertEqual(Scoring.stars(movesUsed: 3, par: 3), 3)
        XCTAssertEqual(Scoring.stars(movesUsed: 5, par: 3), 2)
        XCTAssertEqual(Scoring.stars(movesUsed: 6, par: 3), 1)
    }
}

final class SolverTests: XCTestCase {
    func testPlainLockParIsMisalignedRings() {
        let spec = LockSpec(ringCount: 3, steps: 8)
        let t = Solver.distances(for: spec)
        XCTAssertEqual(t.movesToOpen([0, 0, 0]), 0)
        XCTAssertEqual(t.movesToOpen([3, 0, 5]), 2)
        XCTAssertEqual(t.movesToOpen([1, 2, 3]), 3)
    }

    func testEncodeDecodeRoundTrip() {
        let t = Solver.distances(for: LockSpec(ringCount: 3, steps: 8))
        for code in [0, 1, 77, 511] { XCTAssertEqual(t.encode(t.decode(code)), code) }
    }

    func testHintFollowsAnOptimalPath() {
        let spec = LockSpec(ringCount: 4, steps: 8, links: [Link(from: 1, to: 2, factor: -1), Link(from: 2, to: 3, factor: 1)])
        let t = Solver.distances(for: spec)
        var p = LockPuzzle(spec: spec, positions: [3, 5, 2, 7], par: 0, moveLimit: 20)
        let par = t.movesToOpen(p.positions)!
        var steps = 0
        while let m = Solver.bestMove(for: p, table: t) {
            p.turn(ring: m.ring, by: m.delta)
            steps += 1
            XCTAssertLessThanOrEqual(steps, par)
        }
        XCTAssertTrue(p.isOpen)
        XCTAssertEqual(steps, par)
    }

    func testUnreachableStatesAreMarked() {
        // Ring 1 is rusted and nothing drives it: only states with ring 1 at 0 can open.
        let spec = LockSpec(ringCount: 2, steps: 4, rusted: [1])
        let t = Solver.distances(for: spec)
        XCTAssertNil(t.movesToOpen([0, 1]))
        XCTAssertEqual(t.movesToOpen([2, 0]), 1)
    }
}

final class GeneratorTests: XCTestCase {
    func testFirstLevelsAreSolvableAndMatchPar() {
        for level in 1...120 {
            let p = Generator.make(level: level)
            let t = Solver.distances(for: p.spec)
            let d = t.movesToOpen(p.positions)
            XCTAssertNotNil(d, "level \(level) must be solvable")
            XCTAssertEqual(d, p.par, "level \(level) par must be exact")
            XCTAssertEqual(Solver.playOut(p, table: t), p.par, "level \(level) must be playable in par with ice/cracks")
            XCTAssertGreaterThan(p.par, 0, "level \(level) must not start open")
            XCTAssertGreaterThan(p.moveLimit, p.par)
            let c = LevelCurve.config(for: level)
            XCTAssertEqual(p.spec.ringCount, c.rings)
        }
    }

    func testSameLevelSameLock() {
        XCTAssertEqual(Generator.make(level: 42), Generator.make(level: 42))
        XCTAssertNotEqual(Generator.make(level: 42), Generator.make(level: 43))
    }

    func testLateLevelsSolvable() {
        for level in [61, 64, 70, 75, 80, 95, 99, 100, 150, 200, 324, 500] {
            let p = Generator.make(level: level)
            XCTAssertEqual(Solver.distances(for: p.spec).movesToOpen(p.positions), p.par, "level \(level)")
            XCTAssertEqual(Solver.playOut(p), p.par, "level \(level) hint path")
            XCTAssertTrue(p.spec.rusted.count < p.spec.ringCount)
        }
    }

    func testCurveGrows() {
        XCTAssertEqual(LevelCurve.config(for: 1).rings, 2)
        XCTAssertTrue(LevelCurve.config(for: 10).isBoss)
        XCTAssertEqual(LevelCurve.config(for: 60).rings, 5)
        XCTAssertLessThanOrEqual(LevelCurve.config(for: 1000).rings, 5)
    }
}

final class ProgressTests: XCTestCase {
    func testTreasureEveryThirdLevel() {
        XCTAssertNil(World.treasure(forLevel: 1))
        XCTAssertEqual(World.treasure(forLevel: 3), TreasureID(location: .shop, index: 0))
        XCTAssertEqual(World.treasure(forLevel: 27), TreasureID(location: .shop, index: 8))
        XCTAssertEqual(World.treasure(forLevel: 30), TreasureID(location: .harbor, index: 0))
        XCTAssertEqual(World.location(forLevel: 28), .harbor)
        XCTAssertEqual(World.location(forLevel: 27 * 4 + 1), .garden)
        XCTAssertEqual(World.location(forLevel: World.storyLevels + 1), .shop)
        XCTAssertTrue(World.isGoldenRound(level: World.storyLevels + 1))
    }

    func testRecordWin() {
        var progress = PlayerProgress()
        let coins0 = progress.coins
        var p = LockPuzzle(spec: LockSpec(ringCount: 1, steps: 8), positions: [1], par: 1, moveLimit: 3)
        p.turn(ring: 0, by: -1)
        var r = progress.recordWin(level: 1, puzzle: p)
        XCTAssertEqual(r.stars, 3)
        XCTAssertEqual(progress.coins, coins0 + 25)
        XCTAssertEqual(progress.level, 2)
        XCTAssertNil(r.treasure)

        progress.level = 3
        r = progress.recordWin(level: 3, puzzle: p)
        XCTAssertTrue(r.isNewTreasure)
        r = progress.recordWin(level: 3, puzzle: p)
        XCTAssertFalse(r.isNewTreasure, "replay gives no new treasure")
        XCTAssertEqual(progress.level, 4)
        XCTAssertEqual(progress.ownedTreasures(in: .shop).count, 1)
    }

    func testBoostersAndCoins() {
        var progress = PlayerProgress()
        XCTAssertTrue(progress.spend(.oil))
        XCTAssertFalse(progress.spend(.oil))
        progress.add(.oil, 2)
        XCTAssertEqual(progress.count(.oil), 2)
        XCTAssertFalse(progress.spendCoins(10_000))
        XCTAssertTrue(progress.spendCoins(50))
    }

    func testProgressCodableRoundTrip() throws {
        var progress = PlayerProgress()
        progress.treasures.insert(TreasureID(location: .palace, index: 4))
        progress.bestStars[7] = 2
        let data = try JSONEncoder().encode(progress)
        XCTAssertEqual(try JSONDecoder().decode(PlayerProgress.self, from: data), progress)
    }
}
