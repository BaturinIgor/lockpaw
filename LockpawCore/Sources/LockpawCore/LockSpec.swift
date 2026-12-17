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

/// The fixed build of one lock. Ring 0 is the innermost ring.
///
/// Ring features (see docs/design.md):
/// - rusted: cannot be turned by hand, still follows links; oil removes rust.
/// - doubleNotch: has a second notch opposite the first, so it is aligned at 0 or steps/2.
/// - dark: its notch is hidden unless it points within one click of the top (UI only).
/// - fragile[r] = k: can be turned by hand k times, then it cracks and stays where it is.
/// - iced[r] = n: frozen for the first n moves of the lock, then it thaws.
public struct LockSpec: Codable, Hashable, Sendable {
    public let ringCount: Int
    /// Click positions in a full turn of a ring (8 = every 45°).
    public let steps: Int
    public let links: [Link]
    public private(set) var rusted: Set<Int>
    public var doubleNotch: Set<Int> = []
    public var dark: Set<Int> = []
    public var fragile: [Int: Int] = [:]
    public var iced: [Int: Int] = [:]
    /// Seconds for a timed boss lock, nil = no timer.
    public var timeLimit: Int?

    public init(ringCount: Int, steps: Int, links: [Link] = [], rusted: Set<Int> = [],
                doubleNotch: Set<Int> = [], dark: Set<Int> = [], fragile: [Int: Int] = [:],
                iced: [Int: Int] = [:], timeLimit: Int? = nil) {
        precondition(ringCount >= 1 && ringCount <= 6, "1...6 rings")
        precondition(steps >= 2 && steps <= 16, "2...16 steps")
        let inRange = { (r: Int) in r >= 0 && r < ringCount }
        precondition(links.allSatisfy { inRange($0.from) && inRange($0.to) })
        precondition(rusted.allSatisfy(inRange) && doubleNotch.allSatisfy(inRange) && dark.allSatisfy(inRange))
        precondition(fragile.keys.allSatisfy(inRange) && fragile.values.allSatisfy { $0 >= 1 })
        precondition(iced.keys.allSatisfy(inRange) && iced.values.allSatisfy { $0 >= 1 })
        self.ringCount = ringCount
        self.steps = steps
        self.links = links
        self.rusted = rusted
        self.doubleNotch = doubleNotch
        self.dark = dark
        self.fragile = fragile
        self.iced = iced
        self.timeLimit = timeLimit
    }

    /// Whether the build allows turning the ring by hand at all (rust). Ice and cracks are lock state, see LockPuzzle.
    public func canTurnByHand(_ ring: Int) -> Bool {
        ring >= 0 && ring < ringCount && !rusted.contains(ring)
    }

    public func isAligned(ring: Int, at position: Int) -> Bool {
        let p = wrap(position)
        return p == 0 || (doubleNotch.contains(ring) && steps % 2 == 0 && p == steps / 2)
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

    /// The parts that the distance table depends on (rust, links, notches). Ice, cracks, dark and timer do not change it.
    public var solverKey: LockSpec {
        LockSpec(ringCount: ringCount, steps: steps, links: links, rusted: rusted, doubleNotch: doubleNotch)
    }
}
