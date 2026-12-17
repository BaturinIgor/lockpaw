/// One playable lock: its build, where every ring's notch is now, and the move budget.
/// Position 0 = notch straight up. +1 = one click clockwise. The lock opens when every ring is aligned.
public struct LockPuzzle: Codable, Equatable, Sendable {
    public private(set) var spec: LockSpec
    public private(set) var positions: [Int]
    public let par: Int
    public let moveLimit: Int
    public private(set) var movesUsed: Int = 0
    public private(set) var extraMoves: Int = 0
    /// Hand turns per ring (for fragile rings).
    public private(set) var handTurns: [Int]
    /// Boosters used on this lock (stethoscope, oil, hourglass). Feeds the "clean streak" scratch ticket.
    public private(set) var boostersUsed: Int = 0
    /// Set when a timed lock runs out of time.
    public private(set) var timedOut = false
    public let start: [Int]

    public init(spec: LockSpec, positions: [Int], par: Int, moveLimit: Int) {
        precondition(positions.count == spec.ringCount)
        self.spec = spec
        self.positions = positions.map { spec.wrap($0) }
        self.start = self.positions
        self.par = par
        self.moveLimit = moveLimit
        self.handTurns = [Int](repeating: 0, count: spec.ringCount)
    }

    public var isOpen: Bool { positions.indices.allSatisfy { spec.isAligned(ring: $0, at: positions[$0]) } }
    public var movesLeft: Int { max(0, moveLimit + extraMoves - movesUsed) }
    public var isOutOfMoves: Bool { !isOpen && (movesLeft == 0 || timedOut) }
    public var isFinished: Bool { isOpen || isOutOfMoves }

    public func isFrozen(_ ring: Int) -> Bool { (spec.iced[ring] ?? 0) > movesUsed }
    /// Moves left until an iced ring thaws (0 = free).
    public func thawIn(_ ring: Int) -> Int { max(0, (spec.iced[ring] ?? 0) - movesUsed) }
    public func isCracked(_ ring: Int) -> Bool {
        guard let limit = spec.fragile[ring] else { return false }
        return handTurns[ring] >= limit
    }
    /// Hand turns left on a fragile ring, nil if the ring is not fragile.
    public func turnsLeft(_ ring: Int) -> Int? { spec.fragile[ring].map { max(0, $0 - handTurns[ring]) } }

    /// Whether the player can grab this ring right now.
    public func canTurn(_ ring: Int) -> Bool {
        !isFinished && spec.canTurnByHand(ring) && !isFrozen(ring) && !isCracked(ring)
    }

    /// Turns `ring` by `delta` clicks (one gesture = one move, whatever its size).
    /// Returns the signed change applied to every ring (for animation), or nil if nothing happened.
    @discardableResult
    public mutating func turn(ring: Int, by delta: Int) -> [Int]? {
        guard canTurn(ring) else { return nil }
        // Keep the direction of the gesture and drop whole turns (+9 on 8 steps = +1, -7 stays -7).
        let clipped = delta % spec.steps
        guard clipped != 0 else { return nil }
        let change = spec.effect(of: ring, delta: clipped)
        for i in 0..<positions.count {
            positions[i] = spec.wrap(positions[i] + change[i])
        }
        movesUsed += 1
        handTurns[ring] += 1
        return change
    }

    /// Hourglass booster / rewarded ad: more moves.
    public mutating func addMoves(_ count: Int) {
        precondition(count > 0)
        extraMoves += count
        timedOut = false
        boostersUsed += 1
    }

    /// Oil booster: removes rust from a ring, or ice, or mends a cracked ring. Returns false if there was nothing to fix.
    @discardableResult
    public mutating func oil(_ ring: Int) -> Bool {
        if spec.rusted.contains(ring) {
            spec.removeRust(ring)
        } else if isFrozen(ring) {
            spec.iced[ring] = nil
        } else if isCracked(ring) {
            spec.fragile[ring] = nil
        } else {
            return false
        }
        boostersUsed += 1
        return true
    }

    /// Rings the oil booster would fix, best first.
    public var oilTargets: [Int] {
        positions.indices.filter { spec.rusted.contains($0) || isFrozen($0) || isCracked($0) }
    }

    public mutating func noteHintUsed() { boostersUsed += 1 }

    /// A timed lock ran out of seconds.
    public mutating func timeUp() { if !isOpen { timedOut = true } }

    /// Back to the start of this lock (extra moves and oil are kept so a retry stays fair).
    public mutating func restart() {
        positions = start
        movesUsed = 0
        handTurns = [Int](repeating: 0, count: spec.ringCount)
        timedOut = false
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
