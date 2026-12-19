import LockpawCore
import SwiftUI

/// «Тур по музею»: a 20-tile loop around the screen. The die tumbles ~0.7 s, then the raccoon token hops
/// tile by tile (0.2 s per hop, arc + squash), the landing tile flashes and its rewards pop.
struct BoardView: View {
    @EnvironmentObject private var store: GameStore
    @State private var tokenTile = 0
    @State private var hop = false
    @State private var dieFace = 1
    @State private var dieSpin = 0.0
    @State private var rolling = false
    @State private var lastRoll: BoardRoll?
    @State private var flashTile: Int?
    @State private var popup: [Reward]?
    @State private var lapChest = false

    private let n = DiceBoard.tiles.count
    @State private var twinkle = 0
    private let twinkleTimer = Timer.publish(every: 0.35, on: .main, in: .common).autoconnect()

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width - 32, geo.size.height * 0.62)
            VStack(spacing: 12) {
                HStack {
                    Button { store.goHub() } label: { Text("‹").font(.system(size: 24, weight: .heavy)).frame(width: 44, height: 44) }
                        .buttonStyle(PlateButtonStyle())
                    Spacer()
                    Text("Museum Tour").font(.system(size: 24, weight: .heavy, design: .rounded))
                    Spacer()
                    Text("Lap \(store.progress.boardLaps + 1)").font(.system(size: 14, weight: .bold)).frame(width: 60)
                }
                Spacer(minLength: 0)
                ZStack {
                    ArtView(name: "board_bg") { RoundedRectangle(cornerRadius: 20).fill(Palette.panel) }
                    ForEach(0..<n, id: \.self) { i in
                        tile(i, side: side).position(point(i, side: side))
                    }
                    // Big lap chest in the middle.
                    ArtView(name: "board_bigchest") {
                        RoundedRectangle(cornerRadius: 10).fill(Palette.gold).frame(width: side * 0.3, height: side * 0.22)
                    }
                    .frame(width: side * 0.34)
                    .breathing(0.04, period: 2)
                    .scaleEffect(lapChest ? 1.2 : 1)
                    .offset(y: -side * 0.08)
                    die(size: side * 0.2).offset(y: side * 0.14)
                    token(side: side)
                }
                .frame(width: side, height: side)
                Spacer(minLength: 0)
                Button { roll() } label: {
                    Text(store.progress.dice > 0 ? "Roll (\(store.progress.dice) dice)" : "Open locks to get dice")
                        .frame(maxWidth: .infinity, minHeight: 56)
                }
                .buttonStyle(PlateButtonStyle(prominent: store.progress.dice > 0))
                .pulsing(store.progress.dice > 0 && !rolling)
                .shineSweep()
                .disabled(store.progress.dice == 0 || rolling)
            }
            .padding(16)
            .foregroundStyle(.white)
        }
        .background(Palette.bg.ignoresSafeArea())
        .overlay {
            if let r = popup {
                RewardPopup(title: lastRoll?.completedLap == true ? "Lap complete!" : "Found", lines: r.map(RewardText.short)) { popup = nil }
            }
        }
        .onAppear { tokenTile = store.progress.boardTile }
        .onReceive(twinkleTimer) { _ in twinkle += 1 }
    }

    /// Tiles run clockwise around a square: 6 per side (corners shared), tile 0 at the bottom-left.
    private func point(_ i: Int, side: CGFloat) -> CGPoint {
        let per = n / 4                         // 5 steps per side
        let step = (side - side * 0.12) / CGFloat(per)
        let m = side * 0.06
        let s = i / per, k = CGFloat(i % per)
        switch s {
        case 0: return CGPoint(x: m, y: side - m - k * step)           // left side, going up
        case 1: return CGPoint(x: m + k * step, y: m)                  // top, going right
        case 2: return CGPoint(x: side - m, y: m + k * step)           // right side, going down
        default: return CGPoint(x: side - m - k * step, y: side - m)   // bottom, going left
        }
    }

    private func tile(_ i: Int, side: CGFloat) -> some View {
        let t = DiceBoard.tiles[i]
        let color: Color = switch t {
        case .start: Palette.brass
        case .coins: Color(red: 0.85, green: 0.7, blue: 0.25)
        case .gift: Color(red: 0.75, green: 0.25, blue: 0.25)
        case .booster: Color(red: 0.25, green: 0.45, blue: 0.75)
        case .mystery: Color(red: 0.45, green: 0.3, blue: 0.65)
        case .jackpot: Palette.gold
        case .shortcut: Color(red: 0.25, green: 0.6, blue: 0.35)
        case .plain: Color(red: 0.45, green: 0.32, blue: 0.22)
        }
        let s = side * 0.105
        return RoundedRectangle(cornerRadius: 6).fill(color)
            .frame(width: s, height: s)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(flashTile == i ? 1 : 0.2), lineWidth: flashTile == i ? 4 : 1))
            .scaleEffect(flashTile == i ? 1.25 : 1)
            // Reward tiles twinkle one at a time so the board never sits still.
            .overlay(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(t != .plain && (i * 7 + twinkle) % n == 0 ? 0.45 : 0)))
            .animation(.easeInOut(duration: 0.3), value: twinkle)
    }

    private func token(side: CGFloat) -> some View {
        ArtView(name: "board_token") {
            Circle().fill(Color.white).overlay(Circle().stroke(Palette.brass, lineWidth: 3))
        }
        .frame(width: side * 0.09, height: side * 0.09)
        .breathing(0.05, period: 1.6)
        .scaleEffect(x: hop ? 0.9 : 1, y: hop ? 1.15 : 1)
        .position(point(tokenTile, side: side))
        .offset(y: hop ? -side * 0.05 : 0)
    }

    private func die(size: CGFloat) -> some View {
        ArtView(name: "dice_\(dieFace)") {
            RoundedRectangle(cornerRadius: size * 0.2).fill(Color(white: 0.95))
                .overlay(Text("\(dieFace)").font(.system(size: size * 0.5, weight: .heavy)).foregroundStyle(.black))
        }
        .frame(width: size, height: size)
        .rotation3DEffect(.degrees(dieSpin), axis: (x: 1, y: 1, z: 0.3))
    }

    private func roll() {
        guard !rolling, let r = store.rollDice() else { return }
        rolling = true
        lastRoll = r
        // Tumble: the face flickers, then lands on the rolled value with a heavy thud.
        for k in 0..<10 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.07 * Double(k)) {
                dieFace = Int.random(in: 1...6)
                withAnimation(.linear(duration: 0.07)) { dieSpin += 72 }
                Haptics.tick()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.72) {
            dieFace = min(6, r.value)
            withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { dieSpin = 0 }
            Haptics.heavy()
            hopAlong(r.path, index: 0, roll: r)
        }
    }

    private func hopAlong(_ path: [Int], index: Int, roll r: BoardRoll) {
        guard index < path.count else { land(r); return }
        withAnimation(.easeOut(duration: 0.1)) { hop = true }
        withAnimation(.easeInOut(duration: 0.2)) { tokenTile = path[index] }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { withAnimation(.easeIn(duration: 0.1)) { hop = false } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.21) {
            Haptics.light()
            if path[index] == 0 && r.completedLap {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.4)) { lapChest = true }
            }
            hopAlong(path, index: index + 1, roll: r)
        }
    }

    private func land(_ r: BoardRoll) {
        withAnimation(.spring(response: 0.25, dampingFraction: 0.4)) { flashTile = r.path.last }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            withAnimation { flashTile = nil; lapChest = false }
            rolling = false
            store.syncCoins()
            if !r.rewards.isEmpty { popup = r.rewards } else { Haptics.light() }
        }
    }
}
