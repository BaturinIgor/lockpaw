/// Locations of the curiosity collection, in the order the player meets them.
public enum Location: String, Codable, CaseIterable, Sendable {
    case shop, harbor, palace, clock, vault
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

    public static func < (a: TreasureID, b: TreasureID) -> Bool {
        let la = Location.allCases.firstIndex(of: a.location)!, lb = Location.allCases.firstIndex(of: b.location)!
        return la != lb ? la < lb : a.index < b.index
    }
}

public enum World {
    public static let treasuresPerLocation = 9
    /// A treasure every 3 levels → 27 levels per chapter.
    public static let levelsPerTreasure = 3
    public static var levelsPerChapter: Int { treasuresPerLocation * levelsPerTreasure }

    /// 0-based chapter of a level.
    public static func chapter(forLevel level: Int) -> Int { (max(1, level) - 1) / levelsPerChapter }

    /// Chapters cycle through the locations; the 6th chapter goes back to the shop (golden versions later).
    public static func location(forLevel level: Int) -> Location {
        Location.allCases[chapter(forLevel: level) % Location.allCases.count]
    }

    /// The treasure that this level's chest holds, or nil for a level that pays coins only.
    public static func treasure(forLevel level: Int) -> TreasureID? {
        let inChapter = (max(1, level) - 1) % levelsPerChapter + 1
        guard inChapter % levelsPerTreasure == 0 else { return nil }
        return TreasureID(location: location(forLevel: level), index: inChapter / levelsPerTreasure - 1)
    }
}
