/// Builds levels. Every lock it returns can be opened, and its par is the true fewest-moves count
/// that the hint path can actually play (ice and cracks included).
public enum Generator {
    /// The lock for a level number. Same level = same lock on every device.
    public static func make(level: Int) -> LockPuzzle {
        make(config: LevelCurve.config(for: level), seed: UInt64(max(1, level)) &* 0x2545_F491_4F6C_DD1D)
    }

    public static func make(config: LevelConfig, seed: UInt64) -> LockPuzzle {
        var rng = SeededRNG(seed: seed)
        var fallback: (spec: LockSpec, start: [Int], par: Int)?

        for _ in 0..<60 {
            var spec = randomSpec(config: config, rng: &rng)
            let table = Solver.distances(for: spec)
            let maxAligned = config.rings / 3
            var inRange: [Int] = []
            var best: (code: Int, d: Int)?
            for code in 0..<table.distance.count {
                let d = Int(table.distance[code])
                if d <= 0 { continue }
                let state = table.decode(code)
                if state.indices.filter({ spec.isAligned(ring: $0, at: state[$0]) }).count > maxAligned { continue }
                if d >= config.minPar && d <= config.maxPar { inRange.append(code) }
                if best == nil || abs(d - config.minPar) < abs(best!.d - config.minPar) { best = (code, d) }
            }
            if !inRange.isEmpty {
                let start = table.decode(inRange[Int(rng.next() % UInt64(inRange.count))])
                let par = Int(table.distance[table.encode(start)])
                addStateFeatures(&spec, config: config, start: start, table: table, rng: &rng)
                return LockPuzzle(spec: spec, positions: start, par: par, moveLimit: par + config.slack)
            }
            if let b = best, fallback == nil || abs(b.d - config.minPar) < abs(fallback!.par - config.minPar) {
                fallback = (spec, table.decode(b.code), b.d)
            }
        }
        if let f = fallback {
            return LockPuzzle(spec: f.spec, positions: f.start, par: f.par, moveLimit: f.par + config.slack)
        }
        // Cannot happen for sane configs; a plain lock is always solvable.
        let spec = LockSpec(ringCount: config.rings, steps: config.steps)
        var start = [Int](repeating: 1, count: config.rings)
        start[0] = config.steps / 2
        return LockPuzzle(spec: spec, positions: start, par: config.rings, moveLimit: config.rings + config.slack)
    }

    static func randomSpec(config: LevelConfig, rng: inout SeededRNG) -> LockSpec {
        let n = config.rings
        var pairs: [(Int, Int)] = []
        for a in 0..<n { for b in 0..<n where a != b { pairs.append((a, b)) } }
        pairs.shuffle(using: &rng)
        var links: [Link] = []
        var used = Set<[Int]>()
        for (a, b) in pairs where links.count < min(config.links, n - 1) {
            let key = [min(a, b), max(a, b)]
            if used.contains(key) { continue }
            // Mostly neighbouring rings: easier to read on screen.
            if abs(a - b) > 1 && rng.next() % 3 != 0 { continue }
            used.insert(key)
            links.append(Link(from: a, to: b, factor: links.count < config.gears ? -1 : 1))
        }
        // Rust only on rings that some link moves, otherwise the ring could never be fixed without oil.
        var rusted = Set<Int>()
        for r in Array(Set(links.map { $0.to })).sorted().shuffled(using: &rng) where rusted.count < config.rusted {
            if rusted.count + 1 < n { rusted.insert(r) }
        }
        var doubles = Set<Int>()
        for r in Array(0..<n).shuffled(using: &rng) where doubles.count < config.doubles && !rusted.contains(r) {
            doubles.insert(r)
        }
        return LockSpec(ringCount: n, steps: config.steps, links: links, rusted: rusted, doubleNotch: doubles,
                        timeLimit: config.timeLimit)
    }

    /// Dark, fragile and iced rings don't change the distance table; they are added once the start is known
    /// and kept only if the hint path still opens the lock in exactly par moves.
    static func addStateFeatures(_ spec: inout LockSpec, config: LevelConfig, start: [Int], table: DistanceTable,
                                 rng: inout SeededRNG) {
        let base = spec
        let par = table.movesToOpen(start) ?? 0
        let probe = LockPuzzle(spec: base, positions: start, par: par, moveLimit: par + 8)
        // Rings the optimal hint path turns by hand: those are the ones worth decorating.
        var path: [Int] = []
        var p = probe
        while let m = Solver.bestMove(for: p, table: table) { path.append(m.ring); p.turn(ring: m.ring, by: m.delta) }
        let handRings = Array(Set(path)).sorted().shuffled(using: &rng)

        for r in Array(0..<spec.ringCount).shuffled(using: &rng).prefix(config.darks) { spec.dark.insert(r) }
        // A fragile ring gets exactly one hand turn: you have to get it right the first time.
        for r in handRings.prefix(config.fragiles) { spec.fragile[r] = 1 }
        // Ice thaws after enough other moves that the player can do the rest first.
        if config.ices > 0, par >= 2, let r = handRings.first(where: { spec.fragile[$0] == nil }) {
            spec.iced[r] = max(1, min(par - 1, 2))
        }
        let check = LockPuzzle(spec: spec, positions: start, par: par, moveLimit: par + 8)
        if Solver.playOut(check, table: table) != par {
            spec.iced = [:]
            let retry = LockPuzzle(spec: spec, positions: start, par: par, moveLimit: par + 8)
            if Solver.playOut(retry, table: table) != par { spec.fragile = [:] }
        }
    }
}
