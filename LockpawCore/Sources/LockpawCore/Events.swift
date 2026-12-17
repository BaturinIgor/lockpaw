/// Seasonal events. Same lock core with the event's own frame, rings and treasures, plus a reward track.
/// The main prize (an outfit) is winnable by play only; the golden track (a purchase) doubles track rewards.
public enum EventKind: String, Codable, CaseIterable, Sendable {
    case newyear, valentine, halloween, lunar, spring, summer

    /// Start month/day and length in days (UTC dates; the app passes today's date in).
    public var window: (month: Int, day: Int, days: Int) {
        switch self {
        case .newyear: (12, 20, 16)
        case .lunar: (2, 1, 14)
        case .valentine: (2, 9, 7)
        case .spring: (4, 1, 14)
        case .summer: (7, 1, 14)
        case .halloween: (10, 24, 10)
        }
    }

    public var skin: String {
        switch self {
        case .newyear: "santa"
        case .valentine: "valentine"
        case .halloween: "witch"
        case .lunar: "lunar"
        case .spring: "spring"
        case .summer: "summer"
        }
    }

    public var artKey: String { "ev_\(rawValue)" }

    /// The event running on a calendar date (year-agnostic; New Year wraps into January). Valentine wins over Lunar.
    public static func active(month: Int, day: Int) -> EventKind? {
        let order: [EventKind] = [.valentine, .newyear, .lunar, .spring, .summer, .halloween]
        return order.first { $0.contains(month: month, day: day) }
    }

    public func contains(month: Int, day: Int) -> Bool {
        let start = Self.dayOfYear(window.month, window.day)
        let today = Self.dayOfYear(month, day)
        let end = start + window.days
        return (today >= start && today < end) || (end > 365 && today < end - 365)
    }

    static func dayOfYear(_ month: Int, _ day: Int) -> Int {
        let before = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334]
        return before[max(1, min(12, month)) - 1] + day
    }
}

public enum EventTrack {
    /// Event keys needed for each step (cumulative). 10 steps; a daily player reaches the end in ~6 days.
    public static let thresholds = [5, 12, 20, 30, 42, 56, 72, 90, 110, 135]

    /// Steps 1...9 each give one event treasure plus a small reward; step 10 is the outfit.
    public static func rewards(step: Int, event: EventKind) -> [Reward] {
        if step == thresholds.count { return [.skin(event.skin), .rubies(20)] }
        let small: [Reward] = [.coins(100), .dice(2), .booster(.stethoscope, 1), .coins(200), .wheelSpin(1),
                               .booster(.oil, 1), .dice(4), .coins(300), .rubies(10)]
        return [small[(step - 1) % small.count]]
    }

    /// Event keys for an opened lock. The golden track doubles track rewards, not keys.
    public static func keysForWin(stars: Int, isBoss: Bool) -> Int { 1 + stars + (isBoss ? 3 : 0) }

    /// How many steps a key total has reached.
    public static func stepsReached(keys: Int) -> Int { thresholds.filter { keys >= $0 }.count }
}

/// Per-event saved state.
public struct EventProgress: Codable, Equatable, Sendable {
    public var kind: EventKind
    /// Year the event started, so next year's run starts fresh.
    public var year: Int
    public var keys = 0
    public var claimedSteps = 0
    public var goldenTrack = false

    public init(kind: EventKind, year: Int) { self.kind = kind; self.year = year }

    /// Event treasures found (one per claimed step up to 9).
    public var treasuresFound: Int { min(claimedSteps, 9) }
}
