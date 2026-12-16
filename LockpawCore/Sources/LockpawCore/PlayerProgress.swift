public enum Booster: String, Codable, CaseIterable, Sendable {
    /// Removes rust from one ring.
    case oil
    /// Shows the next best move.
    case stethoscope
    /// +5 moves.
    case hourglass
}

public struct WinReward: Equatable, Sendable {
    public let stars: Int
    public let coins: Int
    public let treasure: TreasureID?
    /// False when the treasure was already in the collection (replay or a repeated chapter).
    public let isNewTreasure: Bool
}

/// Everything saved for the player. Codable so the app can keep it locally and later in Firestore.
public struct PlayerProgress: Codable, Equatable, Sendable {
    public static let hourglassMoves = 5

    /// The next level to play.
    public var level: Int = 1
    public var coins: Int = 100
    /// Best stars per finished level.
    public var bestStars: [Int: Int] = [:]
    public var treasures: Set<TreasureID> = []
    public var boosters: [Booster: Int] = [.oil: 1, .stethoscope: 3, .hourglass: 2]

    public init() {}

    public var totalStars: Int { bestStars.values.reduce(0, +) }

    public func count(_ booster: Booster) -> Int { boosters[booster, default: 0] }

    /// Spends one booster. Returns false if there is none.
    public mutating func spend(_ booster: Booster) -> Bool {
        guard count(booster) > 0 else { return false }
        boosters[booster, default: 0] -= 1
        return true
    }

    public mutating func add(_ booster: Booster, _ amount: Int = 1) {
        boosters[booster, default: 0] += amount
    }

    public mutating func spendCoins(_ amount: Int) -> Bool {
        guard amount >= 0, coins >= amount else { return false }
        coins -= amount
        return true
    }

    /// Coins for a win: 10 + 5 per star, doubled on boss levels.
    public static func coins(stars: Int, isBoss: Bool) -> Int {
        (10 + 5 * stars) * (isBoss ? 2 : 1)
    }

    /// Records an opened lock. Replaying an old level can raise its stars but pays only coins.
    @discardableResult
    public mutating func recordWin(level played: Int, puzzle: LockPuzzle) -> WinReward {
        precondition(puzzle.isOpen, "record only opened locks")
        let stars = puzzle.stars
        let isBoss = LevelCurve.config(for: played).isBoss
        let coinsWon = Self.coins(stars: stars, isBoss: isBoss)
        coins += coinsWon
        bestStars[played] = max(bestStars[played] ?? 0, stars)
        var treasure: TreasureID?
        var isNew = false
        if let t = World.treasure(forLevel: played) {
            treasure = t
            isNew = treasures.insert(t).inserted
        }
        if played == level { level += 1 }
        return WinReward(stars: stars, coins: coinsWon, treasure: treasure, isNewTreasure: isNew)
    }

    public func ownedTreasures(in location: Location) -> [TreasureID] {
        treasures.filter { $0.location == location }.sorted()
    }
}
