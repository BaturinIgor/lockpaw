/// What a level is made of. The generator turns this plus a seed into a concrete lock.
public struct LevelConfig: Codable, Equatable, Sendable {
    public var rings: Int
    public var steps: Int
    public var links: Int
    /// How many of `links` are gears (opposite direction).
    public var gears: Int
    public var rusted: Int
    /// Wanted fewest-moves-to-open range. The generator falls back to the closest it can find.
    public var minPar: Int
    public var maxPar: Int
    /// Spare moves on top of par.
    public var slack: Int
    public var isBoss: Bool

    public init(rings: Int, steps: Int = 8, links: Int = 0, gears: Int = 0, rusted: Int = 0,
                minPar: Int, maxPar: Int, slack: Int, isBoss: Bool = false) {
        self.rings = rings; self.steps = steps; self.links = links; self.gears = gears
        self.rusted = rusted; self.minPar = minPar; self.maxPar = maxPar; self.slack = slack
        self.isBoss = isBoss
    }
}

/// Difficulty by level number. First pass, to be tuned with bot playtests and Igor's phone.
public enum LevelCurve {
    public static func config(for level: Int) -> LevelConfig {
        let lv = max(1, level)
        let boss = lv % 10 == 0
        var c: LevelConfig
        switch lv {
        case 1:
            c = LevelConfig(rings: 2, minPar: 2, maxPar: 2, slack: 4)
        case 2...3:
            c = LevelConfig(rings: 3, minPar: 2, maxPar: 3, slack: 4)
        case 4...9:
            c = LevelConfig(rings: 3, links: 1, minPar: 2, maxPar: 3, slack: 3)
        case 10...25:
            c = LevelConfig(rings: lv % 3 == 0 ? 4 : 3, links: lv < 16 ? 1 : 2, gears: lv < 16 ? 0 : 1,
                            minPar: 3, maxPar: 4, slack: 3)
        case 26...50:
            c = LevelConfig(rings: 4, links: 2, gears: 1, rusted: lv >= 35 && lv % 5 == 0 ? 1 : 0,
                            minPar: 3, maxPar: 5, slack: 2)
        default:
            c = LevelConfig(rings: lv % 4 == 0 ? 5 : 4, links: lv % 3 == 0 ? 3 : 2, gears: lv % 2 == 0 ? 2 : 1,
                            rusted: lv % 4 == 1 ? 1 : 0, minPar: 4, maxPar: 6, slack: 2)
        }
        if boss {
            c.rings = min(5, c.rings + 1)
            c.links = min(c.rings - 1, c.links + 1)
            c.minPar += 1
            c.maxPar += 1
            c.slack += 1
            c.isBoss = true
        }
        c.gears = min(c.gears, c.links)
        return c
    }
}
