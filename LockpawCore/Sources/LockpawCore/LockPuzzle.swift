/// One playable lock: its build, where every ring's notch is now, and the move budget.
/// Position 0 = notch straight up. +1 = one click clockwise. The lock opens when every ring is at 0.
public struct LockPuzzle: Codable, Equatable, Sendable {
    public private(set) var spec: LockSpec
    public private(set) var positions: [Int]
    public let par: Int
    public let moveLimit: Int
    public private(set) var movesUsed: Int = 0
    public private(set) var extraMoves: Int = 0
    public let start: [Int]

    public init(spec: LockSpec, positions: [Int], par: Int, moveLimit: Int) {
        precondition(positions.count == spec.ringCount)
        self.spec = spec
        self.positions = positions.map { spec.wrap($0) }
        self.start = self.positions
        self.par = par
        self.moveLimit = moveLimit
    }

    public var isOpen: Bool { positions.allSatisfy { $0 == 0 } }
    public var movesLeft: Int { max(0, moveLimit + extraMoves - movesUsed) }
    public var isOutOfMoves: Bool { !isOpen && movesLeft == 0 }
    public var isFinished: Bool { isOpen || isOutOfMoves }

    /// Turns `ring` by `delta` clicks (one gesture = one move, whatever its size).
    /// Returns the signed change applied to every ring (for animation), or nil if nothing happened.
    @discardableResult
    public mutating func turn(ring: Int, by delta: Int) -> [Int]? {
        guard !isFinished, spec.canTurnByHand(ring) else { return nil }
        // Keep the direction of the gesture and drop whole turns (+9 on 8 steps = +1, -7 stays -7).
        let clipped = delta % spec.steps
        guard clipped != 0 else { return nil }
        let change = spec.effect(of: ring, delta: clipped)
        for i in 0..<positions.count {
            positions[i] = spec.wrap(positions[i] + change[i])
        }
        movesUsed += 1
        return change
    }

    /// Hourglass booster / rewarded ad: more moves.
    public mutating func addMoves(_ count: Int) {
        precondition(count > 0)
        extraMoves += count
    }

    /// Oil booster: the ring can be turned by hand again. Returns false if it was not rusted.
    @discardableResult
    public mutating func oil(_ ring: Int) -> Bool {
        guard spec.rusted.contains(ring) else { return false }
        spec.removeRust(ring)
        return true
    }

    /// Back to the start of this lock (moves, extra moves and oil are kept so a retry stays fair).
    public mutating func restart() {
        positions = start
        movesUsed = 0
    }

    /// 3 stars at par or better, 2 within par+2, else 1. 0 if not opened.
    public var stars: Int { isOpen ? Scoring.stars(movesUsed: movesUsed, par: par) : 0 }
}

public enum Scoring {
    public static func stars(movesUsed: Int, par: Int) -> Int {
        if movesUsed <= par { return 3 }
        if movesUsed <= par + 2 { return 2 }
        return 1
    }
}
