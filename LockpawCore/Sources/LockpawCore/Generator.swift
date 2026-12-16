/// Builds levels. Every lock it returns can be opened, and its par is the true fewest-moves count.
public enum Generator {
    /// The lock for a level number. Same level = same lock on every device.
    public static func make(level: Int) -> LockPuzzle {
        make(config: LevelCurve.config(for: level), seed: UInt64(max(1, level)) &* 0x2545_F491_4F6C_DD1D)
    }

    public static func make(config: LevelConfig, seed: UInt64) -> LockPuzzle {
        var rng = SeededRNG(seed: seed)
        var fallback: (spec: LockSpec, start: [Int], par: Int)?

        for _ in 0..<60 {
            let spec = randomSpec(config: config, rng: &rng)
            let table = Solver.distances(for: spec)
            // Candidate starts: reachable, in the par range, and with few rings already aligned.
            let maxAligned = config.rings / 3
            var inRange: [Int] = []
            var best: (code: Int, d: Int)?
            for code in 0..<table.distance.count {
                let d = Int(table.distance[code])
                if d <= 0 { continue }
                let state = table.decode(code)
                if state.filter({ $0 == 0 }).count > maxAligned { continue }
                // Rusted rings that start misaligned are fine (links fix them); nothing else to filter.
                if d >= config.minPar && d <= config.maxPar { inRange.append(code) }
                if best == nil || abs(d - config.minPar) < abs(best!.d - config.minPar) { best = (code, d) }
            }
            if !inRange.isEmpty {
                let code = inRange[Int(rng.next() % UInt64(inRange.count))]
                let par = Int(table.distance[code])
                return LockPuzzle(spec: spec, positions: table.decode(code), par: par, moveLimit: par + config.slack)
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
            // No two links on the same pair of rings, in either direction.
            let key = [min(a, b), max(a, b)]
            if used.contains(key) { continue }
            // Mostly neighbouring rings: easier to read on screen.
            if abs(a - b) > 1 && rng.next() % 3 != 0 { continue }
            used.insert(key)
            links.append(Link(from: a, to: b, factor: links.count < config.gears ? -1 : 1))
        }
        // Rust only on rings that some link moves, otherwise the ring could never be fixed without oil.
        var rusted = Set<Int>()
        let driven = Array(Set(links.map { $0.to })).sorted().shuffled(using: &rng)
        for r in driven where rusted.count < config.rusted {
            // Keep at least one ring turnable by hand.
            if rusted.count + 1 < n { rusted.insert(r) }
        }
        return LockSpec(ringCount: n, steps: config.steps, links: links, rusted: rusted)
    }
}
