public enum Booster: String, Codable, CaseIterable, Sendable {
    /// Removes rust, ice or a crack from one ring.
    case oil
    /// Shows the next best move.
    case stethoscope
    /// +5 moves (or +30 seconds on a timed lock).
    case hourglass
}

/// Anything the game can hand out. Sources: wins, wheel, dice board, chests, daily lock, events, shop.
public enum Reward: Codable, Hashable, Sendable {
    case coins(Int)
    case rubies(Int)
    case booster(Booster, Int)
    case dice(Int)
    case wheelSpin(Int)
    case scratchTicket(Int)
    case skin(String)

    /// Rough value in coins, used to order rewards on cards and to balance tables.
    public var coinValue: Int {
        switch self {
        case .coins(let n): n
        case .rubies(let n): n * 20
        case .booster(_, let n): n * 60
        case .dice(let n): n * 25
        case .wheelSpin(let n): n * 50
        case .scratchTicket(let n): n * 40
        case .skin: 2000
        }
    }
}

/// A weighted table. Odds are shown in the UI (Apple rules for random rewards).
public struct RewardTable: Sendable {
    public let entries: [(reward: Reward, weight: Int)]

    public init(_ entries: [(Reward, Int)]) {
        precondition(!entries.isEmpty && entries.allSatisfy { $0.1 > 0 })
        self.entries = entries.map { (reward: $0.0, weight: $0.1) }
    }

    public var totalWeight: Int { entries.reduce(0) { $0 + $1.weight } }

    /// Chance of entry `i` in percent, for the odds screen.
    public func percent(_ i: Int) -> Double { Double(entries[i].weight) * 100 / Double(totalWeight) }

    public func roll<G: RandomNumberGenerator>(using rng: inout G) -> (index: Int, reward: Reward) {
        var x = Int(rng.next() % UInt64(totalWeight))
        for (i, e) in entries.enumerated() {
            if x < e.weight { return (i, e.reward) }
            x -= e.weight
        }
        return (entries.count - 1, entries.last!.reward)
    }
}
