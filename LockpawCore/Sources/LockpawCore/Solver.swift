/// Exact solver. Every move (ring r, +d) is undone by (r, -d), so the state graph is undirected and
/// one multi-source BFS from all open states gives the fewest moves to open the lock from ANY state.
/// Moves are additive, so their order never matters: an optimal solution turns each ring at most once.
public struct DistanceTable: Sendable {
    public let spec: LockSpec
    /// -1 = cannot be opened from this state.
    public let distance: [Int8]

    public func encode(_ positions: [Int]) -> Int {
        var code = 0
        for p in positions.reversed() { code = code * spec.steps + spec.wrap(p) }
        return code
    }

    public func decode(_ code: Int) -> [Int] {
        var c = code
        var result = [Int](repeating: 0, count: spec.ringCount)
        for i in 0..<spec.ringCount {
            result[i] = c % spec.steps
            c /= spec.steps
        }
        return result
    }

    /// Fewest moves to open from `positions`, nil if impossible.
    public func movesToOpen(_ positions: [Int]) -> Int? {
        let d = distance[encode(positions)]
        return d < 0 ? nil : Int(d)
    }
}

public struct Move: Equatable, Hashable, Sendable {
    public let ring: Int
    /// Signed clicks, the shortest way round (for 8 steps: -3...4).
    public let delta: Int
}

public enum Solver {
    /// All moves possible in this build. Deltas are the shortest signed form.
    public static func moves(for spec: LockSpec) -> [Move] {
        var result: [Move] = []
        for r in 0..<spec.ringCount where spec.canTurnByHand(r) {
            for d in 1..<spec.steps {
                let signed = d > spec.steps / 2 ? d - spec.steps : d
                result.append(Move(ring: r, delta: signed))
            }
        }
        return result
    }

    public static func distances(for spec: LockSpec) -> DistanceTable {
        let key = spec.solverKey
        let count = key.stateCount
        var dist = [Int8](repeating: -1, count: count)
        let effects = moves(for: key).map { key.effect(of: $0.ring, delta: $0.delta) }
        let table = DistanceTable(spec: key, distance: [])
        var queue = [Int](repeating: 0, count: count)
        var head = 0, tail = 0
        for code in 0..<count {
            let s = table.decode(code)
            if s.indices.allSatisfy({ key.isAligned(ring: $0, at: s[$0]) }) {
                dist[code] = 0
                queue[tail] = code; tail += 1
            }
        }
        while head < tail {
            let code = queue[head]; head += 1
            let level = dist[code]
            if level == Int8.max { continue }
            let state = table.decode(code)
            for effect in effects {
                var next = state
                for i in 0..<next.count where effect[i] != 0 {
                    next[i] = key.wrap(next[i] + effect[i])
                }
                let nc = table.encode(next)
                if dist[nc] < 0 {
                    dist[nc] = level + 1
                    queue[tail] = nc; tail += 1
                }
            }
        }
        return DistanceTable(spec: key, distance: dist)
    }

    /// One optimal move the player can make right now (stethoscope hint), respecting ice and cracks.
    /// Nil if open, unsolvable, or the only useful ring is still frozen.
    public static func bestMove(for puzzle: LockPuzzle, table: DistanceTable? = nil) -> Move? {
        guard !puzzle.isFinished else { return nil }
        let t = (table?.spec == puzzle.spec.solverKey) ? table! : distances(for: puzzle.spec)
        guard let now = t.movesToOpen(puzzle.positions) else { return nil }
        for move in moves(for: puzzle.spec) where puzzle.canTurn(move.ring) {
            let effect = puzzle.spec.effect(of: move.ring, delta: move.delta)
            let next = zip(puzzle.positions, effect).map { $0 + $1 }
            if let d = t.movesToOpen(next), d == now - 1 { return move }
        }
        return nil
    }

    /// Plays the lock with hints only. Returns the moves needed, or nil if the hint path gets stuck
    /// (ice or cracks block every optimal move). The generator uses it to keep par exact.
    public static func playOut(_ puzzle: LockPuzzle, table: DistanceTable? = nil) -> Int? {
        var p = puzzle
        let t = table ?? distances(for: p.spec)
        var used = 0
        while !p.isOpen {
            guard let m = bestMove(for: p, table: t) else { return nil }
            p.turn(ring: m.ring, by: m.delta)
            used += 1
            if used > 64 { return nil }
        }
        return used
    }
}
