/// Exact solver. Every move (ring r, +d) is undone by (r, -d), so the state graph is undirected and
/// one BFS from the open state gives the fewest moves to open the lock from ANY state.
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
        let count = spec.stateCount
        var dist = [Int8](repeating: -1, count: count)
        let moves = moves(for: spec)
        let effects = moves.map { spec.effect(of: $0.ring, delta: $0.delta) }
        let table = DistanceTable(spec: spec, distance: [])
        var queue = [Int](repeating: 0, count: count)
        var head = 0, tail = 0
        dist[0] = 0
        queue[tail] = 0; tail += 1
        while head < tail {
            let code = queue[head]; head += 1
            let level = dist[code]
            if level == Int8.max { continue }
            let state = table.decode(code)
            for effect in effects {
                var next = state
                for i in 0..<next.count where effect[i] != 0 {
                    next[i] = spec.wrap(next[i] + effect[i])
                }
                let nc = table.encode(next)
                if dist[nc] < 0 {
                    dist[nc] = level + 1
                    queue[tail] = nc; tail += 1
                }
            }
        }
        return DistanceTable(spec: spec, distance: dist)
    }

    /// One optimal move from the current state (stethoscope hint). Nil if open or unsolvable.
    public static func bestMove(for puzzle: LockPuzzle, table: DistanceTable? = nil) -> Move? {
        guard !puzzle.isOpen else { return nil }
        let t = (table?.spec == puzzle.spec) ? table! : distances(for: puzzle.spec)
        guard let now = t.movesToOpen(puzzle.positions) else { return nil }
        for move in moves(for: puzzle.spec) {
            let effect = puzzle.spec.effect(of: move.ring, delta: move.delta)
            let next = zip(puzzle.positions, effect).map { $0 + $1 }
            if let d = t.movesToOpen(next), d == now - 1 { return move }
        }
        return nil
    }
}
