import LockpawCore
import SwiftUI

/// The play screen. TEMPORARY look: plain panels and system font until the Gemini UI kit is in.
/// Rules from «Жуки»: nothing wider than the screen, 16 pt side margins, text >= 12 pt, no scroll, no system alerts.
struct GameView: View {
    @EnvironmentObject private var store: GameStore

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 12) {
                hud
                Spacer(minLength: 0)
                LockView(puzzle: store.puzzle, ringTurns: store.ringTurns, hint: store.hint) { ring, clicks in
                    store.turn(ring: ring, clicks: clicks)
                }
                .frame(maxWidth: min(geo.size.width - 32, geo.size.height * 0.55))
                Spacer(minLength: 0)
                boosters
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay { overlay }
        }
        .background(Color(red: 0.16, green: 0.11, blue: 0.08).ignoresSafeArea())
    }

    private var hud: some View {
        HStack(spacing: 8) {
            plate(title: "Level", value: "\(store.playingLevel)" + (store.config.isBoss ? " ★" : ""))
            plate(title: "Moves", value: "\(store.puzzle.movesLeft)")
            plate(title: "Coins", value: "\(store.progress.coins)")
        }
    }

    private func plate(title: LocalizedStringKey, value: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 20, weight: .heavy, design: .rounded)).monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08)))
    }

    private var boosters: some View {
        HStack(spacing: 8) {
            boosterButton("Oil", .oil, enabled: !store.puzzle.spec.rusted.isEmpty) { store.useOil() }
            boosterButton("Listen", .stethoscope, enabled: true) { store.useStethoscope() }
            boosterButton("+5", .hourglass, enabled: true) { store.useHourglass() }
            Button { store.restart() } label: {
                Text("Retry").font(.system(size: 14, weight: .bold)).frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(PlateButtonStyle())
        }
    }

    private func boosterButton(_ title: LocalizedStringKey, _ booster: Booster, enabled: Bool,
                               action: @escaping () -> Void) -> some View {
        let count = store.progress.count(booster)
        return Button(action: action) {
            VStack(spacing: 2) {
                Text(title).font(.system(size: 14, weight: .bold))
                Text("\(count)").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(PlateButtonStyle())
        .disabled(!enabled || count == 0 || store.puzzle.isFinished && booster != .hourglass)
        .opacity(!enabled || count == 0 ? 0.45 : 1)
    }

    @ViewBuilder
    private var overlay: some View {
        if store.puzzle.isOpen, let reward = store.lastReward {
            card {
                Text("Unlocked!").font(.system(size: 28, weight: .heavy, design: .rounded))
                Text(String(repeating: "★", count: reward.stars) + String(repeating: "☆", count: 3 - reward.stars))
                    .font(.system(size: 32))
                    .foregroundStyle(.yellow)
                Text("+\(reward.coins) coins").font(.system(size: 16, weight: .semibold))
                if let t = reward.treasure {
                    Text(reward.isNewTreasure ? "New treasure: \(t.location.rawValue) #\(t.index + 1)"
                                              : "Treasure already in the collection")
                        .font(.system(size: 14))
                        .multilineTextAlignment(.center)
                }
                Button("Next lock") { store.next() }.buttonStyle(PlateButtonStyle(prominent: true))
            }
        } else if store.puzzle.isOutOfMoves {
            card {
                Text("Out of moves").font(.system(size: 24, weight: .heavy, design: .rounded))
                Button("+5 moves (\(store.progress.count(.hourglass)))") { store.useHourglass() }
                    .buttonStyle(PlateButtonStyle(prominent: true))
                    .disabled(store.progress.count(.hourglass) == 0)
                Button("Try again") { store.restart() }.buttonStyle(PlateButtonStyle())
            }
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 14, content: content)
                .padding(24)
                .frame(maxWidth: 320)
                .background(RoundedRectangle(cornerRadius: 24).fill(Color(red: 0.27, green: 0.19, blue: 0.13)))
                .padding(.horizontal, 16)
        }
        .transition(.opacity)
    }
}

struct PlateButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold))
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 14)
                .fill(prominent ? Color(red: 0.85, green: 0.62, blue: 0.2) : Color.white.opacity(0.12)))
            .foregroundStyle(.white)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
    }
}
