/// Locations of the curiosity collection, in the order the player meets them (one chapter each).
public enum Location: String, Codable, CaseIterable, Sendable {
    case shop, harbor, palace, clock, garden, tomb, ice, jungle, vault, space, circus, dragon

    /// Art names from the Gemini prompt files (lock_<key>_face.png, bg_<key>.png, treasures_<key>.png, container_<key>.png).
    public var artKey: String { rawValue }
}

/// Outer frames of the lock. The rotating rings are the same round disc in every frame.
public enum LockFrame: String, Codable, CaseIterable, Sendable {
    case padlock, safe, door, heart, crown, skull, star, shell, egg, book, lantern

    /// frame_<key>.png from part 2; the padlock uses the location's own lock_<location>_body.png.
    public var artName: String? { self == .padlock ? nil : "frame_\(rawValue)" }
}

public enum Rarity: String, Codable, CaseIterable, Sendable, Comparable {
    case common, rare, epic, legendary

    public static func < (a: Rarity, b: Rarity) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }

    /// Bonus coins when this treasure is found for the first time.
    public var findBonus: Int {
        switch self {
        case .common: 20
        case .rare: 40
        case .epic: 80
        case .legendary: 150
        }
    }
}

/// A collectible treasure: location + slot 0...8 (matches treasures_<location>.png, 3x3 grid, row by row).
public struct TreasureID: Codable, Hashable, Sendable, Comparable {
    public let location: Location
    public let index: Int

    public init(location: Location, index: Int) {
        precondition(index >= 0 && index < World.treasuresPerLocation)
        self.location = location
        self.index = index
    }

    /// Slots 0–4 common, 5–6 rare, 7 epic, 8 legendary (the last one of a chapter is the boss's prize).
    public var rarity: Rarity {
        switch index {
        case 0...4: .common
        case 5...6: .rare
        case 7: .epic
        default: .legendary
        }
    }

    /// Localization key, e.g. "treasure.shop.0".
    public var nameKey: String { "treasure.\(location.rawValue).\(index)" }

    public static func < (a: TreasureID, b: TreasureID) -> Bool {
        let la = Location.allCases.firstIndex(of: a.location)!, lb = Location.allCases.firstIndex(of: b.location)!
        return la != lb ? la < lb : a.index < b.index
    }
}

/// New lock rules, each introduced at a fixed level with a one-screen tutorial.
public enum Mechanic: String, Codable, CaseIterable, Sendable {
    case belt, boss, gear, double, rust, dark, timer, fragile, ice

    public var introLevel: Int {
        switch self {
        case .belt: 4
        case .boss: 10
        case .gear: 16
        case .double: 22
        case .rust: 35
        case .dark: 48
        case .timer: 60
        case .fragile: 75
        case .ice: 95
        }
    }

    /// The mechanic that is new on this level, if any.
    public static func introduced(atLevel level: Int) -> Mechanic? {
        allCases.first { $0.introLevel == level }
    }

    public static func unlocked(atLevel level: Int) -> Set<Mechanic> {
        Set(allCases.filter { $0.introLevel <= level })
    }
}

public enum World {
    public static let treasuresPerLocation = 9
    /// A treasure every 3 levels → 27 levels per chapter, 324 levels for the 12 locations.
    public static let levelsPerTreasure = 3
    public static var levelsPerChapter: Int { treasuresPerLocation * levelsPerTreasure }
    public static var storyLevels: Int { levelsPerChapter * Location.allCases.count }

    /// 0-based chapter of a level.
    public static func chapter(forLevel level: Int) -> Int { (max(1, level) - 1) / levelsPerChapter }

    /// Past the last location the chapters cycle again and hand out GOLDEN versions of the treasures.
    public static func location(forLevel level: Int) -> Location {
        Location.allCases[chapter(forLevel: level) % Location.allCases.count]
    }

    public static func isGoldenRound(level: Int) -> Bool { max(1, level) > storyLevels }

    /// Level within its chapter, 1...27.
    public static func levelInChapter(_ level: Int) -> Int { (max(1, level) - 1) % levelsPerChapter + 1 }

    /// The treasure that this level's chest holds, or nil for a level that pays coins only.
    public static func treasure(forLevel level: Int) -> TreasureID? {
        let inChapter = levelInChapter(level)
        guard inChapter % levelsPerTreasure == 0 else { return nil }
        return TreasureID(location: location(forLevel: level), index: inChapter / levelsPerTreasure - 1)
    }

    /// Frame of the lock on a level: bosses get a safe, the treasure level of a chapter rotates through
    /// the shaped frames so the player sees a new lock shape every few levels.
    public static func frame(forLevel level: Int) -> LockFrame {
        let lv = max(1, level)
        if lv < 7 { return .padlock }
        if LevelCurve.isBoss(lv) { return .safe }
        let shaped: [LockFrame] = [.padlock, .heart, .door, .padlock, .star, .crown, .padlock, .shell, .egg, .padlock, .book, .lantern, .padlock, .skull]
        return shaped[(lv * 7 + chapter(forLevel: lv)) % shaped.count]
    }
}
