import XCTest
import LockpawCore

final class MechanicsTests: XCTestCase {
    func testDoubleNotchOpensHalfway() {
        let spec = LockSpec(ringCount: 2, steps: 8, doubleNotch: [1])
        var p = LockPuzzle(spec: spec, positions: [1, 5], par: 2, moveLimit: 4)
        p.turn(ring: 0, by: -1)
        XCTAssertFalse(p.isOpen)
        p.turn(ring: 1, by: -1) // 4 = opposite notch
        XCTAssertTrue(p.isOpen)
        XCTAssertEqual(Solver.distances(for: spec).movesToOpen([0, 4]), 0)
    }

    func testFragileRingCracksAfterOneTurn() {
        let spec = LockSpec(ringCount: 2, steps: 8, fragile: [0: 1])
        var p = LockPuzzle(spec: spec, positions: [2, 1], par: 2, moveLimit: 5)
        XCTAssertEqual(p.turnsLeft(0), 1)
        p.turn(ring: 0, by: 1) // wrong way
        XCTAssertTrue(p.isCracked(0))
        XCTAssertNil(p.turn(ring: 0, by: -3))
        XCTAssertTrue(p.oil(0), "oil mends a crack")
        XCTAssertNotNil(p.turn(ring: 0, by: -3))
    }

    func testIceThawsAfterMoves() {
        let spec = LockSpec(ringCount: 3, steps: 8, iced: [2: 2])
        var p = LockPuzzle(spec: spec, positions: [1, 1, 1], par: 3, moveLimit: 5)
        XCTAssertTrue(p.isFrozen(2))
        XCTAssertNil(p.turn(ring: 2, by: -1))
        XCTAssertNil(Solver.bestMove(for: p).map { $0.ring == 2 ? $0 : nil } ?? nil)
        p.turn(ring: 0, by: -1)
        XCTAssertEqual(p.thawIn(2), 1)
        p.turn(ring: 1, by: -1)
        XCTAssertFalse(p.isFrozen(2))
        p.turn(ring: 2, by: -1)
        XCTAssertTrue(p.isOpen)
        XCTAssertEqual(Solver.playOut(LockPuzzle(spec: spec, positions: [1, 1, 1], par: 3, moveLimit: 5)), 3)
    }

    func testTimedLockTimesOut() {
        var p = LockPuzzle(spec: LockSpec(ringCount: 2, steps: 8, timeLimit: 30), positions: [1, 1], par: 2, moveLimit: 9)
        p.timeUp()
        XCTAssertTrue(p.isOutOfMoves)
        p.addMoves(1)
        XCTAssertFalse(p.isFinished)
    }

    func testBoostersCounted() {
        var p = LockPuzzle(spec: LockSpec(ringCount: 1, steps: 8, rusted: []), positions: [1], par: 1, moveLimit: 2)
        p.noteHintUsed()
        XCTAssertEqual(p.boostersUsed, 1)
    }

    func testMechanicsIntroducedInOrderAndAlone() {
        var last = 0
        for m in Mechanic.allCases {
            XCTAssertGreaterThan(m.introLevel, last); last = m.introLevel
            XCTAssertEqual(Mechanic.introduced(atLevel: m.introLevel), m)
        }
        let c = LevelCurve.config(for: Mechanic.fragile.introLevel)
        XCTAssertEqual(c.fragiles, 1)
        XCTAssertEqual(c.ices + c.darks + c.doubles + c.rusted, 0, "intro level shows only the new mechanic")
        XCTAssertEqual(LevelCurve.config(for: Mechanic.double.introLevel).doubles, 1)
        XCTAssertNotNil(LevelCurve.config(for: 60).timeLimit)
        XCTAssertNil(LevelCurve.config(for: 40).timeLimit)
    }

    func testIntroLevelsActuallyShowTheMechanic() {
        XCTAssertFalse(Generator.make(level: Mechanic.double.introLevel).spec.doubleNotch.isEmpty)
        XCTAssertFalse(Generator.make(level: Mechanic.rust.introLevel).spec.rusted.isEmpty)
        XCTAssertFalse(Generator.make(level: Mechanic.dark.introLevel).spec.dark.isEmpty)
        XCTAssertFalse(Generator.make(level: Mechanic.fragile.introLevel).spec.fragile.isEmpty)
        XCTAssertFalse(Generator.make(level: Mechanic.ice.introLevel).spec.iced.isEmpty)
    }

    func testContentSize() {
        XCTAssertEqual(Location.allCases.count, 12)
        XCTAssertEqual(World.storyLevels, 324)
        XCTAssertEqual(TreasureID(location: .tomb, index: 8).rarity, .legendary)
        XCTAssertEqual(World.frame(forLevel: 20), .safe)
        XCTAssertEqual(Set((7...60).map(World.frame(forLevel:))).count, LockFrame.allCases.count)
    }
}

final class MetaTests: XCTestCase {
    func testWheelOddsAndSpins() {
        var rng = SeededRNG(seed: 1)
        var p = PlayerProgress()
        XCTAssertEqual(Wheel.table.entries.count, 8)
        XCTAssertEqual((0..<8).map(Wheel.table.percent).reduce(0, +), 100, accuracy: 0.001)
        XCTAssertNotNil(p.spinWheel(day: 10, source: .free, rng: &rng))
        XCTAssertNil(p.spinWheel(day: 10, source: .free, rng: &rng))
        for _ in 0..<Wheel.adSpinsPerDay { XCTAssertNotNil(p.spinWheel(day: 10, source: .ad, rng: &rng)) }
        XCTAssertNil(p.spinWheel(day: 10, source: .ad, rng: &rng))
        XCTAssertNotNil(p.spinWheel(day: 11, source: .free, rng: &rng), "new day, new free spin")
        XCTAssertEqual(Wheel.stopAngle(index: 0, fullTurns: 5).truncatingRemainder(dividingBy: 360), 0)
    }

    func testDiceBoardLapAndRewards() {
        var rng = SeededRNG(seed: 7)
        var p = PlayerProgress()
        p.dice = 40
        let coins0 = p.coins
        var laps = 0
        for _ in 0..<40 {
            let r = p.rollDice(rng: &rng)!
            XCTAssertEqual(r.path.last, p.boardTile)
            XCTAssertGreaterThanOrEqual(r.path.count, r.value)
            if r.completedLap { laps += 1 }
        }
        XCTAssertEqual(p.boardLaps, laps)
        XCTAssertGreaterThan(laps, 0)
        XCTAssertGreaterThan(p.coins, coins0)
        p.dice = 0
        XCTAssertNil(p.rollDice(rng: &rng))
    }

    func testDailyStreak() {
        var p = PlayerProgress()
        XCTAssertEqual(p.completeDaily(day: 100), DailyLock.rewards(streakDay: 1))
        XCTAssertNil(p.completeDaily(day: 100))
        _ = p.completeDaily(day: 101)
        XCTAssertEqual(p.dailyStreak, 2)
        _ = p.completeDaily(day: 105)
        XCTAssertEqual(p.dailyStreak, 1, "missed days reset the streak")
        let puzzle = DailyLock.puzzle(day: 105, playerLevel: 50)
        XCTAssertEqual(Solver.playOut(puzzle), puzzle.par)
    }

    func testStarChestScratchAndPiggy() {
        var p = PlayerProgress()
        p.level = 20
        for lv in 20..<40 {
            p.level = lv
            let puzzle = openedPuzzle()
            let r = p.recordWin(level: lv, puzzle: puzzle)
            XCTAssertEqual(r.dice, DiceBoard.diceForWin(stars: 3, isBoss: LevelCurve.isBoss(lv)))
        }
        XCTAssertGreaterThanOrEqual(p.totalStars, 60)
        XCTAssertNotNil(p.openStarChest())
        XCTAssertNotNil(p.openStarChest())
        XCTAssertNil(p.openStarChest())
        XCTAssertEqual(p.scratchTickets, 20 / Scratch.streakForTicket)
        var rng = SeededRNG(seed: 3)
        let s = p.useScratch(rng: &rng)!
        XCTAssertEqual(s.windows.count, 3)
        XCTAssertFalse(s.prize.isEmpty)
        XCTAssertEqual(p.piggyRubies, 20 * Piggy.rubiesForWin(stars: 3))
        XCTAssertEqual(p.breakPiggy(), 100)
        XCTAssertEqual(p.piggyRubies, 0)
    }

    func testSetCompletionAndGolden() {
        var p = PlayerProgress()
        for lv in stride(from: 3, through: 27, by: 3) { p.level = lv; p.recordWin(level: lv, puzzle: openedPuzzle()) }
        XCTAssertEqual(p.ownedTreasures(in: .shop).count, 9)
        let golden = World.storyLevels + 3
        p.level = golden
        let r = p.recordWin(level: golden, puzzle: openedPuzzle())
        XCTAssertTrue(r.isGolden && r.isNewTreasure)
        XCTAssertEqual(p.goldenTreasures.count, 1)
    }

    func testMuseumTipsAndSkins() {
        var p = PlayerProgress()
        XCTAssertEqual(p.collectTips(now: 1000), 0, "first visit only starts the clock")
        p.treasures = Set((0..<9).map { TreasureID(location: .shop, index: $0) })
        XCTAssertEqual(p.pendingTips(now: 1000 + 3600), 18)
        XCTAssertEqual(p.pendingTips(now: 1000 + 3600 * 100), 9 * 2 * Museum.maxHoursBanked)
        XCTAssertEqual(Museum.visitorsPresent(treasures: 9), ["bunny", "bear"])
        XCTAssertFalse(p.buySkin("pirate"))
        p.rubies = 500
        XCTAssertTrue(p.buySkin("pirate"))
        XCTAssertFalse(p.buySkin("santa"), "event outfits are not sold")
        p.equip("pirate")
        XCTAssertEqual(p.equippedSkin, "pirate")
    }

    func testEventsCalendarAndTrack() {
        XCTAssertEqual(EventKind.active(month: 12, day: 25), .newyear)
        XCTAssertEqual(EventKind.active(month: 1, day: 3), .newyear)
        XCTAssertEqual(EventKind.active(month: 2, day: 14), .valentine)
        XCTAssertEqual(EventKind.active(month: 10, day: 31), .halloween)
        XCTAssertNil(EventKind.active(month: 9, day: 1))

        var p = PlayerProgress()
        p.syncEvent(year: 2026, month: 12, day: 25)
        p.syncEvent(year: 2027, month: 1, day: 2)
        XCTAssertEqual(p.event?.year, 2026, "New Year keeps going in January")
        p.event!.keys = 1000
        let all = p.claimEventSteps()
        XCTAssertTrue(all.contains(.skin("santa")))
        XCTAssertTrue(p.skins.contains("santa"))
        let retro = p.unlockGoldenTrack()
        XCTAssertFalse(retro.isEmpty)
        XCTAssertFalse(retro.contains(.skin("santa")))
        XCTAssertEqual(p.claimEventSteps(), [])
    }

    func testProgressCodableRoundTrip() throws {
        var progress = PlayerProgress()
        progress.syncEvent(year: 2026, month: 12, day: 25)
        progress.seenMechanics.insert(.gear)
        progress.goldenTreasures.insert(TreasureID(location: .dragon, index: 8))
        let data = try JSONEncoder().encode(progress)
        XCTAssertEqual(try JSONDecoder().decode(PlayerProgress.self, from: data), progress)
    }

    private func openedPuzzle() -> LockPuzzle {
        var p = LockPuzzle(spec: LockSpec(ringCount: 1, steps: 8), positions: [1], par: 1, moveLimit: 3)
        p.turn(ring: 0, by: -1)
        return p
    }
}
