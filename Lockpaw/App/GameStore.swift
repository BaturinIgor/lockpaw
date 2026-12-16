import Foundation
import LockpawCore
import SwiftUI

/// Owns the saved progress and the lock being played. The views only read it and call its actions.
@MainActor
final class GameStore: ObservableObject {
    private static let saveKey = "progress.v1"

    @Published private(set) var progress: PlayerProgress
    @Published private(set) var playingLevel: Int
    @Published private(set) var puzzle: LockPuzzle
    /// Unwrapped ring angles in clicks, so a turn from 7 to 0 animates forward, not all the way back.
    @Published private(set) var ringTurns: [Double]
    @Published private(set) var hint: Move?
    @Published private(set) var lastReward: WinReward?

    private var table: DistanceTable?

    init() {
        let saved = UserDefaults.standard.data(forKey: Self.saveKey)
            .flatMap { try? JSONDecoder().decode(PlayerProgress.self, from: $0) }
        let progress = saved ?? PlayerProgress()
        self.progress = progress
        self.playingLevel = progress.level
        let puzzle = Generator.make(level: progress.level)
        self.puzzle = puzzle
        self.ringTurns = puzzle.positions.map(Double.init)
    }

    var config: LevelConfig { LevelCurve.config(for: playingLevel) }
    var location: Location { World.location(forLevel: playingLevel) }

    /// Called when a drag ends. `clicks` is the snapped, signed number of clicks.
    func turn(ring: Int, clicks: Int) {
        guard let change = puzzle.turn(ring: ring, by: clicks) else { return }
        hint = nil
        for i in ringTurns.indices { ringTurns[i] += Double(change[i]) }
        if puzzle.isOpen {
            lastReward = progress.recordWin(level: playingLevel, puzzle: puzzle)
            save()
        }
    }

    func useStethoscope() {
        guard !puzzle.isFinished, progress.spend(.stethoscope) else { return }
        if table?.spec != puzzle.spec { table = Solver.distances(for: puzzle.spec) }
        hint = Solver.bestMove(for: puzzle, table: table)
        save()
    }

    func useHourglass() {
        guard !puzzle.isOpen, progress.spend(.hourglass) else { return }
        puzzle.addMoves(PlayerProgress.hourglassMoves)
        save()
    }

    /// Oils the first rusted ring.
    func useOil() {
        guard !puzzle.isFinished, let ring = puzzle.spec.rusted.sorted().first, progress.spend(.oil) else { return }
        puzzle.oil(ring)
        table = nil
        save()
    }

    func restart() {
        puzzle.restart()
        hint = nil
        ringTurns = puzzle.positions.map(Double.init)
    }

    func next() {
        load(level: progress.level)
    }

    private func load(level: Int) {
        playingLevel = level
        puzzle = Generator.make(level: level)
        ringTurns = puzzle.positions.map(Double.init)
        hint = nil
        lastReward = nil
        table = nil
    }

    private func save() {
        if let data = try? JSONEncoder().encode(progress) {
            UserDefaults.standard.set(data, forKey: Self.saveKey)
        }
    }
}
