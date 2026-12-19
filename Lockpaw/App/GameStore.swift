import Foundation
import LockpawCore
import SwiftUI

enum Screen: Equatable {
    case hub, play, wheel, board, museum
}

/// Phases of the lock-open celebration (timings in docs/design.md, «Анимации»).
enum OpenPhase: Int, Comparable {
    case none, aligned, click, chest, reveal, coins, card
    static func < (a: OpenPhase, b: OpenPhase) -> Bool { a.rawValue < b.rawValue }
}

/// Owns the saved progress and the lock being played. The views only read it and call its actions.
@MainActor
final class GameStore: ObservableObject {
    private static let saveKey = "progress.v2"

    @Published var screen: Screen = .hub
    @Published private(set) var progress: PlayerProgress
    @Published private(set) var playingLevel: Int
    @Published private(set) var isDaily = false
    @Published private(set) var puzzle: LockPuzzle
    /// Unwrapped ring angles in clicks, so a turn from 7 to 0 animates forward, not all the way back.
    @Published private(set) var ringTurns: [Double]
    @Published private(set) var hint: Move?
    @Published private(set) var lastReward: WinReward?
    @Published private(set) var dailyRewards: [Reward]?
    @Published private(set) var openPhase: OpenPhase = .none
    /// Rings that just clicked into place (glow pulse).
    @Published private(set) var justAligned: Set<Int> = []
    @Published private(set) var secondsLeft: Int?
    @Published var tutorial: Mechanic?
    /// Coin counter shown in the HUD; it ticks up while coins fly in.
    @Published private(set) var shownCoins: Int
    /// One move from open: the lock starts to glow.
    @Published private(set) var nearDone = false
    /// Bumped on each notch landing (sparks + rising click).
    @Published private(set) var alignTick = 0
    /// Bumped when confetti should fire on the play screen.
    @Published private(set) var confetti = 0
    /// Epic/legendary treasure: the chest takes longer and shakes harder before it opens.
    var rareReveal: Bool { (lastReward?.treasure?.rarity ?? .common) >= .epic && lastReward?.isNewTreasure == true }
    private var coinsFrom = 0

    private var table: DistanceTable?
    private var timer: Timer?
    private var rng = SystemRandomNumberGenerator()

    init() {
        let saved = UserDefaults.standard.data(forKey: Self.saveKey)
            .flatMap { try? JSONDecoder().decode(PlayerProgress.self, from: $0) }
        var progress = saved ?? PlayerProgress()
        let c = Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "UTC")!, from: Date())
        progress.syncEvent(year: c.year ?? 2026, month: c.month ?? 1, day: c.day ?? 1)
        if progress.lastTipsCollect == 0 { _ = progress.collectTips(now: Date().timeIntervalSince1970) }
        self.progress = progress
        self.shownCoins = progress.coins
        self.playingLevel = progress.level
        let puzzle = Generator.make(level: progress.level)
        self.puzzle = puzzle
        self.ringTurns = puzzle.positions.map(Double.init)
    }

    static var today: Int { Int(Date().timeIntervalSince1970 / 86_400) }
    var now: Double { Date().timeIntervalSince1970 }

    var config: LevelConfig { LevelCurve.config(for: playingLevel) }
    var location: Location { World.location(forLevel: playingLevel) }
    var frame: LockFrame { isDaily ? .padlock : World.frame(forLevel: playingLevel) }

    // MARK: Navigation

    func playStory() { load(level: progress.level); screen = .play }

    func playDaily() {
        guard progress.dailyAvailable(day: Self.today) else { return }
        isDaily = true
        setPuzzle(DailyLock.puzzle(day: Self.today, playerLevel: progress.level))
        screen = .play
    }

    func goHub() { stopTimer(); screen = .hub; shownCoins = progress.coins }

    // MARK: Playing

    /// Called when a drag ends. `clicks` is the snapped, signed number of clicks.
    func turn(ring: Int, clicks: Int) {
        let before = puzzle.positions
        guard let change = puzzle.turn(ring: ring, by: clicks) else { return }
        hint = nil
        for i in ringTurns.indices { ringTurns[i] += Double(change[i]) }
        let nowAligned = Set(puzzle.positions.indices.filter {
            change[$0] != 0 && puzzle.spec.isAligned(ring: $0, at: puzzle.positions[$0]) && !puzzle.spec.isAligned(ring: $0, at: before[$0])
        })
        if !nowAligned.isEmpty {
            justAligned = nowAligned
            alignTick += 1
            let aligned = puzzle.positions.indices.filter { puzzle.spec.isAligned(ring: $0, at: puzzle.positions[$0]) }.count
            Sfx.play("notch", pitch: Float(aligned * 2))
            Haptics.light()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.justAligned = [] }
        }
        Sfx.play("click", volume: 0.6)
        updateNearDone()
        if puzzle.isOpen {
            stopTimer()
            nearDone = false
            win()
        } else if puzzle.isOutOfMoves {
            stopTimer()
            progress.recordLoss()
            save()
        }
    }

    private func win() {
        if isDaily {
            dailyRewards = progress.completeDaily(day: Self.today)
            lastReward = nil
        } else {
            lastReward = progress.recordWin(level: playingLevel, puzzle: puzzle)
        }
        save()
        runOpenSequence()
    }

    private func updateNearDone() {
        guard !puzzle.isFinished else { nearDone = false; return }
        if table?.spec != puzzle.spec.solverKey { table = Solver.distances(for: puzzle.spec) }
        let d = table?.movesToOpen(puzzle.positions)
        withAnimation(.easeInOut(duration: 0.4)) { nearDone = d == 1 }
    }

    /// The celebration: notches glow → click + shackle pop → chest shakes and opens → treasure reveal → coins fly → card.
    /// A new epic or legendary treasure adds 0.8 s of harder shaking before the lid opens.
    private func runOpenSequence() {
        let rare = rareReveal
        let wait = rare ? 0.8 : 0
        let steps: [(Double, OpenPhase, () -> Void)] = [
            (0.25, .aligned, { Haptics.medium(); Sfx.play("notch", pitch: 12) }),
            (0.55, .click, { Haptics.heavy(); Sfx.play("unlock"); Sfx.play("shackle") }),
            (0.95, .chest, { Haptics.light(); Sfx.play("chest_shake") }),
            (1.55 + wait, .reveal, { [weak self] in
                Haptics.success(); Sfx.play("chest_open"); Sfx.play(rare ? "reveal_rare" : "reveal")
                if rare { self?.confetti += 1 }
            }),
            (2.15 + wait, .coins, {}),
            (3.05 + wait, .card, { [weak self] in self?.confetti += 1 }),
        ]
        for (t, phase, fx) in steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in
                guard let self, self.puzzle.isOpen else { return }
                withAnimation(.spring(response: 0.4, dampingFraction: 0.65)) { self.openPhase = phase }
                fx()
                if phase == .coins { self.coinsFrom = self.shownCoins }
            }
        }
    }

    static let flockSize = 10

    /// One coin of the flock reached the HUD: the counter steps up (and hops). The last one lands on the exact total.
    func coinLanded(_ i: Int) {
        Sfx.play("coin", pitch: Float(i), volume: 0.5)
        let to = progress.coins
        shownCoins = i >= Self.flockSize - 1 ? to : coinsFrom + (to - coinsFrom) * (i + 1) / Self.flockSize
    }

    func useStethoscope() {
        guard !puzzle.isFinished, progress.spend(.stethoscope) else { return }
        if table?.spec != puzzle.spec.solverKey { table = Solver.distances(for: puzzle.spec) }
        hint = Solver.bestMove(for: puzzle, table: table)
        puzzle.noteHintUsed()
        save()
    }

    func useHourglass() {
        guard !puzzle.isOpen, progress.spend(.hourglass) else { return }
        puzzle.addMoves(PlayerProgress.hourglassMoves)
        if secondsLeft != nil {
            secondsLeft = (secondsLeft ?? 0) + PlayerProgress.hourglassSeconds
            startTimer()
        }
        save()
    }

    /// Oils the first ring that needs it (rust, ice or crack).
    func useOil() {
        guard !puzzle.isFinished, let ring = puzzle.oilTargets.first, progress.spend(.oil) else { return }
        puzzle.oil(ring)
        table = nil
        save()
    }

    func restart() {
        puzzle.restart()
        hint = nil
        openPhase = .none
        nearDone = false
        ringTurns = puzzle.positions.map(Double.init)
        secondsLeft = puzzle.spec.timeLimit
        startTimer()
    }

    func next() {
        if isDaily { goHub(); return }
        load(level: progress.level)
    }

    private func load(level: Int) {
        isDaily = false
        playingLevel = level
        setPuzzle(Generator.make(level: level))
        if let m = Mechanic.introduced(atLevel: level), !progress.seenMechanics.contains(m) {
            tutorial = m
            progress.seenMechanics.insert(m)
            save()
        }
    }

    private func setPuzzle(_ p: LockPuzzle) {
        puzzle = p
        ringTurns = p.positions.map(Double.init)
        hint = nil
        lastReward = nil
        dailyRewards = nil
        openPhase = .none
        nearDone = false
        table = nil
        shownCoins = progress.coins
        secondsLeft = p.spec.timeLimit
        startTimer()
    }

    // MARK: Timer (boss locks)

    private func startTimer() {
        stopTimer()
        guard secondsLeft != nil, !puzzle.isFinished else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tickTimer() }
        }
    }

    private func tickTimer() {
        guard let s = secondsLeft, tutorial == nil else { return }
        if s <= 1 {
            secondsLeft = 0
            puzzle.timeUp()
            progress.recordLoss()
            stopTimer()
            save()
        } else {
            secondsLeft = s - 1
            if s <= 6 { Haptics.tick() }
        }
    }

    private func stopTimer() { timer?.invalidate(); timer = nil }

    // MARK: Meta screens

    func spinWheel(_ source: PlayerProgress.SpinSource) -> (index: Int, reward: Reward)? {
        let r = progress.spinWheel(day: Self.today, source: source, rng: &rng)
        save()
        return r
    }

    func spinsAvailable() -> (free: Bool, ad: Int, bonus: Int) { progress.spinsAvailable(day: Self.today) }

    func rollDice() -> BoardRoll? {
        let r = progress.rollDice(rng: &rng)
        save()
        return r
    }

    func collectTips() -> Int {
        let n = progress.collectTips(now: now)
        shownCoins = progress.coins
        save()
        return n
    }

    func openStarChest() -> [Reward]? {
        let r = progress.openStarChest()
        save()
        return r
    }

    func scratch() -> PlayerProgress.ScratchResult? {
        let r = progress.useScratch(rng: &rng)
        save()
        return r
    }

    func claimEvent() -> [Reward] {
        let r = progress.claimEventSteps()
        save()
        return r
    }

    func syncCoins() { shownCoins = progress.coins }

    private func save() {
        if let data = try? JSONEncoder().encode(progress) {
            UserDefaults.standard.set(data, forKey: Self.saveKey)
        }
    }
}
