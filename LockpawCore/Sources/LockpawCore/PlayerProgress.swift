public struct WinReward: Equatable, Sendable {
    public let stars: Int
    public let coins: Int
    public let treasure: TreasureID?
    /// False when the treasure was already in the collection (replay).
    public let isNewTreasure: Bool
    /// True when the treasure came from a golden round (after all 12 locations).
    public let isGolden: Bool
    public let dice: Int
    public let piggyRubies: Int
    public let eventKeys: Int
    /// Rewards that this win unlocked on top: star chest, scratch ticket, completed set.
    public let starChestReady: Bool
    public let earnedScratch: Bool
    public let completedSet: Location?
}

/// Everything saved for the player. Codable so the app keeps it locally (and later in Firestore).
/// Time comes in from the app as `day` (days since 1970, UTC) and `now` (seconds since 1970), so the core stays testable.
public struct PlayerProgress: Codable, Equatable, Sendable {
    public static let hourglassMoves = 5
    public static let hourglassSeconds = 30

    /// The next story level to play.
    public var level: Int = 1
    public var coins: Int = 100
    public var rubies: Int = 0
    /// Best stars per finished level.
    public var bestStars: [Int: Int] = [:]
    public var treasures: Set<TreasureID> = []
    public var goldenTreasures: Set<TreasureID> = []
    public var boosters: [Booster: Int] = [.oil: 1, .stethoscope: 3, .hourglass: 2]
    /// Mechanic tutorials already shown.
    public var seenMechanics: Set<Mechanic> = []

    // Dice board
    public var dice: Int = 3
    public var boardTile: Int = 0
    public var boardLaps: Int = 0

    // Wheel
    public var wheelDay: Int = -1
    public var freeSpinUsed = false
    public var adSpinsUsed = 0
    public var bonusSpins = 0

    // Daily lock
    public var dailyDay: Int = -1
    public var dailyStreak: Int = 0

    // Stars → chests, scratch tickets, piggy
    public var starChestsOpened: Int = 0
    public var cleanStreak: Int = 0
    public var scratchTickets: Int = 0
    public var piggyRubies: Int = 0

    // Museum
    public var lastTipsCollect: Double = 0

    // Outfits
    public var skins: Set<String> = ["classic"]
    public var equippedSkin = "classic"

    public var event: EventProgress?

    public init() {}

    public var totalStars: Int { bestStars.values.reduce(0, +) }

    // MARK: Boosters and currencies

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

    public mutating func spendRubies(_ amount: Int) -> Bool {
        guard amount >= 0, rubies >= amount else { return false }
        rubies -= amount
        return true
    }

    public mutating func grant(_ rewards: [Reward]) {
        for r in rewards {
            switch r {
            case .coins(let n): coins += n
            case .rubies(let n): rubies += n
            case .booster(let b, let n): add(b, n)
            case .dice(let n): dice += n
            case .wheelSpin(let n): bonusSpins += n
            case .scratchTicket(let n): scratchTickets += n
            case .skin(let id): skins.insert(id)
            }
        }
    }

    // MARK: Winning

    /// Coins for a win: 10 + 5 per star, doubled on boss levels.
    public static func coins(stars: Int, isBoss: Bool) -> Int {
        (10 + 5 * stars) * (isBoss ? 2 : 1)
    }

    /// Stars that are already in a filled chest waiting to be opened.
    public var starChestReady: Bool { totalStars >= (starChestsOpened + 1) * StarChest.starsPerChest }

    /// Records an opened story lock. Replaying an old level can raise its stars but pays only coins.
    @discardableResult
    public mutating func recordWin(level played: Int, puzzle: LockPuzzle) -> WinReward {
        precondition(puzzle.isOpen, "record only opened locks")
        let stars = puzzle.stars
        let isBoss = LevelCurve.isBoss(played)
        let isNewLevel = played == level
        let coinsWon = Self.coins(stars: stars, isBoss: isBoss)
        coins += coinsWon
        bestStars[played] = max(bestStars[played] ?? 0, stars)

        var treasure: TreasureID?
        var isNew = false
        let golden = World.isGoldenRound(level: played)
        var completed: Location?
        if let t = World.treasure(forLevel: played) {
            treasure = t
            isNew = golden ? goldenTreasures.insert(t).inserted : treasures.insert(t).inserted
            if isNew {
                coins += t.rarity.findBonus
                let set = golden ? goldenTreasures : treasures
                if set.filter({ $0.location == t.location }).count == World.treasuresPerLocation {
                    completed = t.location
                    grant([.rubies(golden ? 50 : 25), .wheelSpin(1)])
                }
            }
        }

        let diceWon = isNewLevel ? DiceBoard.diceForWin(stars: stars, isBoss: isBoss) : 0
        dice += diceWon
        let piggy = level >= Piggy.unlockLevel && isNewLevel ? min(Piggy.rubiesForWin(stars: stars), Piggy.capacity - piggyRubies) : 0
        piggyRubies += piggy

        var keys = 0
        if isNewLevel, event != nil {
            keys = EventTrack.keysForWin(stars: stars, isBoss: isBoss)
            event!.keys += keys
        }

        var scratch = false
        if puzzle.boostersUsed == 0 {
            cleanStreak += 1
            if cleanStreak >= Scratch.streakForTicket { cleanStreak = 0; scratchTickets += 1; scratch = true }
        } else {
            cleanStreak = 0
        }

        if isNewLevel { level += 1 }
        return WinReward(stars: stars, coins: coinsWon, treasure: treasure, isNewTreasure: isNew, isGolden: golden,
                         dice: diceWon, piggyRubies: piggy, eventKeys: keys, starChestReady: starChestReady,
                         earnedScratch: scratch, completedSet: completed)
    }

    /// A lost lock breaks the clean streak.
    public mutating func recordLoss() { cleanStreak = 0 }

    public func ownedTreasures(in location: Location) -> [TreasureID] {
        treasures.filter { $0.location == location }.sorted()
    }

    // MARK: Star chest

    public mutating func openStarChest() -> [Reward]? {
        guard starChestReady else { return nil }
        starChestsOpened += 1
        let r = StarChest.rewards(chestNumber: starChestsOpened)
        grant(r)
        return r
    }

    // MARK: Dice board

    public mutating func rollDice(rng: inout some RandomNumberGenerator, golden: Bool = false) -> BoardRoll? {
        guard dice > 0 else { return nil }
        dice -= 1
        var value = Int(rng.next() % 6) + 1
        if golden { value *= 2 }
        let n = DiceBoard.tiles.count
        var path: [Int] = []
        var pos = boardTile
        var lap = false
        for _ in 0..<value {
            pos += 1
            if pos >= n { pos -= n; lap = true }
            path.append(pos)
        }
        if DiceBoard.tiles[pos] == .shortcut {
            for _ in 0..<DiceBoard.shortcutJump {
                pos += 1
                if pos >= n { pos -= n; lap = true }
                path.append(pos)
            }
        }
        boardTile = pos
        var rewards = DiceBoard.reward(for: DiceBoard.tiles[pos], lap: boardLaps, rng: &rng)
        if lap {
            boardLaps += 1
            rewards += DiceBoard.lapChest
        }
        grant(rewards)
        return BoardRoll(value: value, path: path, landed: DiceBoard.tiles[pos], rewards: rewards, completedLap: lap)
    }

    // MARK: Wheel

    private mutating func rollWheelDay(_ day: Int) {
        if wheelDay != day { wheelDay = day; freeSpinUsed = false; adSpinsUsed = 0 }
    }

    public func spinsAvailable(day: Int) -> (free: Bool, ad: Int, bonus: Int) {
        if wheelDay != day { return (true, Wheel.adSpinsPerDay, bonusSpins) }
        return (!freeSpinUsed, Wheel.adSpinsPerDay - adSpinsUsed, bonusSpins)
    }

    public enum SpinSource: Sendable { case free, ad, bonus }

    /// Spins the wheel. Returns the sector index and its reward, already granted.
    public mutating func spinWheel(day: Int, source: SpinSource, rng: inout some RandomNumberGenerator) -> (index: Int, reward: Reward)? {
        rollWheelDay(day)
        switch source {
        case .free: guard !freeSpinUsed else { return nil }; freeSpinUsed = true
        case .ad: guard adSpinsUsed < Wheel.adSpinsPerDay else { return nil }; adSpinsUsed += 1
        case .bonus: guard bonusSpins > 0 else { return nil }; bonusSpins -= 1
        }
        let r = Wheel.table.roll(using: &rng)
        grant([r.reward])
        return r
    }

    // MARK: Daily lock

    public func dailyAvailable(day: Int) -> Bool { dailyDay != day }

    /// The streak day the next daily win would count as (1...).
    public func nextDailyStreak(day: Int) -> Int { dailyDay == day - 1 ? dailyStreak + 1 : 1 }

    public mutating func completeDaily(day: Int) -> [Reward]? {
        guard dailyAvailable(day: day) else { return nil }
        dailyStreak = nextDailyStreak(day: day)
        dailyDay = day
        let r = DailyLock.rewards(streakDay: dailyStreak)
        grant(r)
        return r
    }

    // MARK: Scratch, piggy, museum, skins

    public struct ScratchResult: Equatable, Sendable {
        /// The three windows, left to right.
        public let windows: [Reward]
        /// What was paid: two of a kind pays that reward twice, otherwise the best window.
        public let prize: [Reward]
    }

    public mutating func useScratch(rng: inout some RandomNumberGenerator) -> ScratchResult? {
        guard scratchTickets > 0 else { return nil }
        scratchTickets -= 1
        let windows = Scratch.scratch(rng: &rng)
        // Two of a kind pays that reward twice; otherwise the best single window.
        let prize: [Reward]
        if windows[2] == windows[0] || windows[2] == windows[1] { prize = [windows[2], windows[2]] }
        else { prize = [windows.max { $0.coinValue < $1.coinValue }!] }
        grant(prize)
        return ScratchResult(windows: windows, prize: prize)
    }

    /// Called after the piggy purchase succeeds. Returns the rubies moved to the wallet.
    public mutating func breakPiggy() -> Int {
        let n = piggyRubies
        rubies += n
        piggyRubies = 0
        return n
    }

    public func pendingTips(now: Double) -> Int {
        guard lastTipsCollect > 0 else { return 0 }
        return Museum.tips(treasures: treasures.count, golden: goldenTreasures.count, hours: (now - lastTipsCollect) / 3600)
    }

    public mutating func collectTips(now: Double) -> Int {
        let n = pendingTips(now: now)
        coins += n
        lastTipsCollect = now
        return n
    }

    public mutating func buySkin(_ id: String) -> Bool {
        guard !skins.contains(id), let item = Skins.shop.first(where: { $0.id == id }), spendRubies(item.rubies) else { return false }
        skins.insert(id)
        return true
    }

    public mutating func equip(_ id: String) { if skins.contains(id) { equippedSkin = id } }

    // MARK: Events

    /// Starts or rolls over the event for today's date.
    public mutating func syncEvent(year: Int, month: Int, day: Int) {
        guard let kind = EventKind.active(month: month, day: day) else { event = nil; return }
        // New Year that started in December keeps its year in January.
        let startYear = (kind == .newyear && month == 1) ? year - 1 : year
        if event?.kind != kind || event?.year != startYear { event = EventProgress(kind: kind, year: startYear) }
    }

    /// Golden track purchase: also pays the doubles of the steps already claimed.
    public mutating func unlockGoldenTrack() -> [Reward] {
        guard var e = event, !e.goldenTrack else { return [] }
        e.goldenTrack = true
        event = e
        var retro: [Reward] = []
        if e.claimedSteps > 0 {
            for step in 1...e.claimedSteps {
                retro += EventTrack.rewards(step: step, event: e.kind).filter { if case .skin = $0 { false } else { true } }
            }
        }
        grant(retro)
        return retro
    }

    /// Claims every reached step of the event track. Golden track doubles everything except the outfit.
    public mutating func claimEventSteps() -> [Reward] {
        guard var e = event else { return [] }
        var all: [Reward] = []
        let reached = EventTrack.stepsReached(keys: e.keys)
        while e.claimedSteps < reached {
            e.claimedSteps += 1
            var r = EventTrack.rewards(step: e.claimedSteps, event: e.kind)
            if e.goldenTrack { r += r.filter { if case .skin = $0 { false } else { true } } }
            all += r
        }
        event = e
        grant(all)
        return all
    }
}
