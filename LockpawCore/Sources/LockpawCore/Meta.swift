/// Fortune wheel styled as a giant safe dial. 8 sectors in order around the wheel (index 0 at the top).
public enum Wheel {
    public static let table = RewardTable([
        (.coins(50), 22), (.booster(.stethoscope, 1), 16), (.coins(100), 16), (.dice(3), 12),
        (.booster(.oil, 1), 12), (.coins(250), 10), (.booster(.hourglass, 2), 9), (.rubies(10), 3),
    ])
    public static let jackpotIndex = 7
    /// One free spin a day, then up to this many for a rewarded ad.
    public static let adSpinsPerDay = 3

    /// Total rotation in degrees so sector `index` stops under the top pointer after `fullTurns` turns.
    /// A random offset inside the sector keeps it from looking scripted.
    public static func stopAngle(index: Int, fullTurns: Int = 5, jitter: Double = 0) -> Double {
        let sector = 360.0 / Double(table.entries.count)
        let j = max(-0.4, min(0.4, jitter)) * sector
        return Double(fullTurns) * 360 + (360 - Double(index) * sector) + j
    }
}

/// «Тур по музею»: a 20-tile loop. Every opened lock gives dice; a lap opens the big chest.
public enum DiceBoard {
    public enum Tile: String, Codable, Sendable {
        case start, plain, coins, gift, booster, mystery, jackpot, shortcut
    }

    public static let tiles: [Tile] = [
        .start, .coins, .plain, .booster, .coins, .mystery, .plain, .gift, .coins, .shortcut,
        .plain, .coins, .booster, .mystery, .coins, .jackpot, .plain, .gift, .coins, .booster,
    ]
    /// Shortcut jumps forward this many tiles.
    public static let shortcutJump = 4

    public static let mysteryTable = RewardTable([
        (.coins(80), 40), (.booster(.stethoscope, 1), 25), (.dice(2), 20), (.rubies(5), 10), (.scratchTicket(1), 5),
    ])
    public static let lapChest: [Reward] = [.coins(500), .rubies(15), .booster(.oil, 1), .booster(.hourglass, 1)]

    public static func reward(for tile: Tile, lap: Int, rng: inout some RandomNumberGenerator) -> [Reward] {
        let scale = 1 + min(lap, 10) / 2
        switch tile {
        case .start, .plain, .shortcut: return []
        case .coins: return [.coins(25 * scale)]
        case .gift: return [.coins(40 * scale), .dice(1)]
        case .booster: return [.booster([Booster.stethoscope, .oil, .hourglass][Int(rng.next() % 3)], 1)]
        case .mystery: return [mysteryTable.roll(using: &rng).reward]
        case .jackpot: return [.coins(150 * scale), .rubies(5)]
        }
    }

    /// Dice for a won lock: 1, +1 for 3 stars, +1 on a boss.
    public static func diceForWin(stars: Int, isBoss: Bool) -> Int { 1 + (stars == 3 ? 1 : 0) + (isBoss ? 1 : 0) }
}

public struct BoardRoll: Equatable, Sendable {
    public let value: Int
    /// Tiles visited in order (for the hop animation), ending on the landing tile.
    public let path: [Int]
    public let landed: DiceBoard.Tile
    public let rewards: [Reward]
    public let completedLap: Bool
}

/// Daily lock: one special easy lock a day. Rewards grow with the streak (day 7 is the big one), a missed day resets it.
public enum DailyLock {
    public static let ladder: [[Reward]] = [
        [.coins(50)], [.booster(.stethoscope, 1)], [.coins(100)], [.dice(3)],
        [.booster(.oil, 1), .coins(100)], [.wheelSpin(1), .coins(150)], [.rubies(10), .dice(5), .coins(300)],
    ]

    public static func rewards(streakDay: Int) -> [Reward] { ladder[(max(1, streakDay) - 1) % ladder.count] }

    /// The daily lock: a seeded medium lock with the mechanics the player already knows.
    public static func puzzle(day: Int, playerLevel: Int) -> LockPuzzle {
        var c = LevelCurve.config(for: max(4, min(playerLevel, 120)))
        c.isBoss = false; c.timeLimit = nil; c.slack += 2
        c.minPar = max(2, c.minPar - 1); c.maxPar = max(c.minPar, c.maxPar - 1)
        return Generator.make(config: c, seed: UInt64(day) &* 0x9E37_79B9 &+ 77)
    }
}

/// Star chests: every 30 stars fills one. Tiers rotate small → medium → large.
public enum StarChest {
    public static let starsPerChest = 30
    public static func rewards(chestNumber: Int) -> [Reward] {
        switch chestNumber % 3 {
        case 1: [.coins(100), .booster(.stethoscope, 1)]
        case 2: [.coins(200), .dice(3), .booster(.oil, 1)]
        default: [.coins(400), .rubies(10), .booster(.hourglass, 2), .wheelSpin(1)]
        }
    }
}

/// Scratch ticket: 3 hidden windows. Earned by opening 3 locks in a row without boosters, and from mystery tiles.
public enum Scratch {
    public static let streakForTicket = 3
    public static let table = RewardTable([
        (.coins(60), 35), (.coins(150), 20), (.booster(.stethoscope, 1), 18), (.dice(3), 15), (.rubies(8), 9), (.rubies(30), 3),
    ])
    /// Three windows; the third copies one of the first two 40% of the time so "two of a kind" feels close.
    public static func scratch(rng: inout some RandomNumberGenerator) -> [Reward] {
        let a = table.roll(using: &rng).reward, b = table.roll(using: &rng).reward
        let c = rng.next() % 10 < 4 ? (rng.next() % 2 == 0 ? a : b) : table.roll(using: &rng).reward
        return [a, b, c]
    }
}

/// Piggy jar: fills with rubies on every win, opened with a purchase (the app sells it). Shown from level 15.
public enum Piggy {
    public static let unlockLevel = 15
    public static let capacity = 300
    public static let fullAt = 150
    public static func rubiesForWin(stars: Int) -> Int { 2 + stars }
}

/// Visitors come to look at the collection and leave tips. Each needs a number of treasures on display.
public enum Museum {
    public static let visitors: [(id: String, treasuresNeeded: Int)] = [
        ("bunny", 1), ("bear", 5), ("mice", 10), ("fox", 18), ("owl", 27), ("hedgehog", 40), ("cat", 60), ("badger", 85),
    ]
    /// Coins per hour per displayed treasure; golden ones count triple.
    public static let coinsPerTreasureHour = 2
    public static let maxHoursBanked = 8

    public static func visitorsPresent(treasures: Int) -> [String] {
        visitors.filter { $0.treasuresNeeded <= treasures }.map(\.id)
    }

    public static func tips(treasures: Int, golden: Int, hours: Double) -> Int {
        let h = max(0, min(Double(maxHoursBanked), hours))
        return Int(Double((treasures + 2 * golden) * coinsPerTreasureHour) * h)
    }
}

/// Raccoon outfits. Event skins are prizes only and never sold.
public enum Skins {
    public static let shop: [(id: String, rubies: Int)] = [
        ("pirate", 120), ("explorer", 120), ("clockmaker", 160), ("ninja", 200), ("wizard", 250), ("astronaut", 300), ("king", 400),
    ]
    public static let eventOnly: Set<String> = ["santa", "valentine", "witch", "lunar", "spring", "summer"]
}
