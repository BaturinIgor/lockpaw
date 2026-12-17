/// What a level is made of. The generator turns this plus a seed into a concrete lock.
public struct LevelConfig: Codable, Equatable, Sendable {
    public var rings: Int
    public var steps: Int
    public var links: Int
    /// How many of `links` are gears (opposite direction).
    public var gears: Int
    public var rusted: Int
    public var doubles: Int = 0
    public var darks: Int = 0
    public var fragiles: Int = 0
    public var ices: Int = 0
    /// Seconds for timed boss locks.
    public var timeLimit: Int?
    /// Wanted fewest-moves-to-open range. The generator falls back to the closest it can find.
    public var minPar: Int
    public var maxPar: Int
    /// Spare moves on top of par.
    public var slack: Int
    public var isBoss: Bool

    public init(rings: Int, steps: Int = 8, links: Int = 0, gears: Int = 0, rusted: Int = 0,
                doubles: Int = 0, darks: Int = 0, fragiles: Int = 0, ices: Int = 0, timeLimit: Int? = nil,
                minPar: Int, maxPar: Int, slack: Int, isBoss: Bool = false) {
        self.rings = rings; self.steps = steps; self.links = links; self.gears = gears
        self.rusted = rusted; self.doubles = doubles; self.darks = darks; self.fragiles = fragiles
        self.ices = ices; self.timeLimit = timeLimit
        self.minPar = minPar; self.maxPar = maxPar; self.slack = slack
        self.isBoss = isBoss
    }
}

/// Difficulty by level number. Mechanics come in at Mechanic.introLevel, each first shown alone on an easy lock,
/// then mixed in. Chapters breathe: the first 3 levels of every chapter are a little easier. Tune with bot playtests.
public enum LevelCurve {
    public static func isBoss(_ level: Int) -> Bool { max(1, level) % 10 == 0 }

    public static func config(for level: Int) -> LevelConfig {
        let lv = max(1, level)
        let has = Mechanic.unlocked(atLevel: lv)
        let intro = Mechanic.introduced(atLevel: lv)
        // A deterministic per-level dice so the mix varies but replays stay the same.
        let roll = (lv &* 2_654_435_761) % 100

        var c: LevelConfig
        switch lv {
        case 1: return LevelConfig(rings: 2, minPar: 2, maxPar: 2, slack: 4)
        case 2...3: return LevelConfig(rings: 3, minPar: 2, maxPar: 3, slack: 4)
        case 4...9: c = LevelConfig(rings: 3, links: 1, minPar: 2, maxPar: 3, slack: 3)
        case 10...30: c = LevelConfig(rings: lv % 3 == 0 ? 4 : 3, links: lv < 16 ? 1 : 2, gears: lv < 16 ? 0 : 1, minPar: 3, maxPar: 4, slack: 3)
        case 31...80: c = LevelConfig(rings: 4, links: 2, gears: 1, minPar: 3, maxPar: 5, slack: 2)
        default: c = LevelConfig(rings: roll < 35 ? 5 : 4, links: roll % 3 == 0 ? 3 : 2, gears: roll % 2 == 0 ? 2 : 1, minPar: 4, maxPar: 6, slack: 2)
        }

        // Mix in the unlocked ring features. A new mechanic is shown alone on its intro level.
        func pick(_ m: Mechanic, chance: Int) -> Int {
            guard has.contains(m) else { return 0 }
            if let intro, intro != m { return 0 }
            return intro == m || roll % 100 < chance ? 1 : 0
        }
        c.doubles = pick(.double, chance: 30)
        c.rusted = pick(.rust, chance: 25)
        c.darks = pick(.dark, chance: 20)
        c.fragiles = pick(.fragile, chance: 20)
        c.ices = pick(.ice, chance: 20)
        if intro != nil && intro != .belt && intro != .gear && intro != .boss {
            c.links = min(c.links, 1); c.gears = 0; c.minPar = 3; c.maxPar = 4; c.slack = 3
        }

        // Chapter openers are a breather.
        if World.levelInChapter(lv) <= 3 && lv > 27 {
            c.slack += 1
            c.maxPar = max(c.minPar, c.maxPar - 1)
        }

        if isBoss(lv) {
            c.rings = min(5, c.rings + 1)
            c.links = min(c.rings - 1, c.links + 1)
            c.minPar += 1
            c.maxPar += 1
            c.slack += 1
            c.isBoss = true
            if has.contains(.timer) && (lv / 10) % 2 == 0 { c.timeLimit = 45 + 10 * c.rings }
        }
        c.gears = min(c.gears, c.links)
        return c
    }
}
