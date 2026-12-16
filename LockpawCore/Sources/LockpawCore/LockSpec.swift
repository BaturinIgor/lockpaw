/// A drive link between two rings: turning `from` also turns `to`.
/// `factor` +1 = a belt (same direction), -1 = a gear (opposite direction).
/// Links do not cascade: turning `to` never moves `from`, and the driven ring does not pass the turn on.
public struct Link: Codable, Hashable, Sendable {
    public let from: Int
    public let to: Int
    public let factor: Int

    public init(from: Int, to: Int, factor: Int) {
        precondition(from != to, "a ring cannot drive itself")
        precondition(factor == 1 || factor == -1, "factor must be +1 or -1")
        self.from = from
        self.to = to
        self.factor = factor
    }

    public var isGear: Bool { factor == -1 }
}

/// The fixed build of one lock: how many rings, how many click positions per turn, links and rust.
/// Ring 0 is the innermost ring.
public struct LockSpec: Codable, Hashable, Sendable {
    public let ringCount: Int
    /// Click positions in a full turn of a ring (8 = every 45°).
    public let steps: Int
    public let links: [Link]
    /// Rusted rings cannot be turned by hand; they still follow links. Oil removes rust.
    public private(set) var rusted: Set<Int>

    public init(ringCount: Int, steps: Int, links: [Link] = [], rusted: Set<Int> = []) {
        precondition(ringCount >= 1 && ringCount <= 6, "1...6 rings")
        precondition(steps >= 2 && steps <= 16, "2...16 steps")
        precondition(links.allSatisfy { $0.from < ringCount && $0.to < ringCount && $0.from >= 0 && $0.to >= 0 })
        precondition(rusted.allSatisfy { $0 >= 0 && $0 < ringCount })
        self.ringCount = ringCount
        self.steps = steps
        self.links = links
        self.rusted = rusted
    }

    public func canTurnByHand(_ ring: Int) -> Bool {
        ring >= 0 && ring < ringCount && !rusted.contains(ring)
    }

    /// Signed change of every ring when `ring` is turned by `delta` steps.
    public func effect(of ring: Int, delta: Int) -> [Int] {
        var result = [Int](repeating: 0, count: ringCount)
        result[ring] = delta
        for link in links where link.from == ring {
            result[link.to] += link.factor * delta
        }
        return result
    }

    /// Links that start at `ring` (shown in the UI as "this ring also turns ...").
    public func links(from ring: Int) -> [Link] { links.filter { $0.from == ring } }

    public mutating func removeRust(_ ring: Int) { rusted.remove(ring) }

    /// Number of distinct states: steps^ringCount.
    public var stateCount: Int {
        var n = 1
        for _ in 0..<ringCount { n *= steps }
        return n
    }

    @inline(__always) public func wrap(_ value: Int) -> Int {
        let m = value % steps
        return m < 0 ? m + steps : m
    }
}
