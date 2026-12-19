import LockpawCore
import SwiftUI

/// The play screen with the lock-open celebration.
/// Rules from «Жуки»: nothing wider than the screen, 16 pt side margins, text >= 12 pt, no scroll, no system alerts.
struct GameView: View {
    @EnvironmentObject private var store: GameStore
    @State private var burst = 0
    @State private var chestWiggle = false
    @State private var raysSpin = false

    private var loc: String { store.isDaily ? "shop" : store.location.artKey }

    var body: some View {
        GeometryReader { geo in
            let lockSize = min(geo.size.width - 32, geo.size.height * 0.5)
            ZStack {
                ArtView(name: "bg_\(loc)") { Palette.bg }
                    .scaledToFill().frame(width: geo.size.width, height: geo.size.height).clipped()
                    .ignoresSafeArea()
                VStack(spacing: 10) {
                    hud
                    Spacer(minLength: 0)
                    lockStage(size: lockSize)
                    chest(width: lockSize * 0.55)
                    Spacer(minLength: 0)
                    boosters
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                coinsFlight(geo: geo)
                Confetti(trigger: store.confetti, count: store.rareReveal ? 70 : 40)
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.5)
                overlay
            }
        }
        .background(Palette.bg.ignoresSafeArea())
        .onChange(of: store.openPhase) { phase in
            if phase == .click || phase == .reveal { burst += 1 }
            if phase == .chest {
                let shakes = store.rareReveal ? 15 : 5
                withAnimation(.easeInOut(duration: store.rareReveal ? 0.06 : 0.08).repeatCount(shakes, autoreverses: true)) { chestWiggle = true }
            }
            if phase == .reveal { chestWiggle = false; withAnimation(.linear(duration: 8).repeatForever(autoreverses: false)) { raysSpin = true } }
            if phase == .none { raysSpin = false }
        }
    }

    // MARK: HUD

    private var hud: some View {
        HStack(spacing: 8) {
            Button { store.goHub() } label: { Text("‹").font(.system(size: 24, weight: .heavy)).frame(width: 44, height: 44) }
                .buttonStyle(PlateButtonStyle())
            plate(title: store.isDaily ? "Daily" : "Level",
                  value: store.isDaily ? "★" : "\(store.playingLevel)" + (store.config.isBoss ? " ★" : ""))
            if let s = store.secondsLeft {
                plate(title: "Time", value: "\(s)").foregroundStyle(s <= 10 ? Color.red : Color.white)
            } else {
                plate(title: "Moves", value: "\(store.puzzle.movesLeft)").hop(on: store.puzzle.movesLeft)
            }
            plate(title: "Coins", value: "\(store.shownCoins)").hop(on: store.shownCoins)
        }
    }

    private func plate(title: LocalizedStringKey, value: String) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 12, weight: .semibold)).opacity(0.7)
            Text(value).font(.system(size: 20, weight: .heavy, design: .rounded)).monospacedDigit()
                .contentTransition(.numericText())
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.35)))
    }

    // MARK: Lock + frame + shackle

    private func lockStage(size: CGFloat) -> some View {
        let open = store.openPhase >= .click
        return ZStack {
            // Shackle (separate sprite so it can pop).
            ArtView(name: "shackle_\(loc)") {
                Capsule().stroke(Palette.brass, lineWidth: size * 0.07)
                    .frame(width: size * 0.5, height: size * 0.75)
                    .mask(Rectangle().frame(height: size * 0.4).offset(y: -size * 0.2))
            }
            .frame(width: size * 0.55)
            .offset(x: open ? size * 0.12 : 0, y: -size * 0.55 + (open ? -size * 0.14 : 0))
            .rotationEffect(.degrees(open ? 18 : 0), anchor: .bottomTrailing)
            // Outer frame / casing around the rings.
            ArtView(name: store.frame.artName ?? "lock_\(loc)_body") {
                Circle().fill(Palette.brass.opacity(0.85)).frame(width: size * 1.08, height: size * 1.08)
            }
            .frame(width: size * 1.12)
            LockView(puzzle: store.puzzle, ringTurns: store.ringTurns, hint: store.hint,
                     faceArt: "lock_\(loc)_face", openPhase: store.openPhase, justAligned: store.justAligned,
                     nearDone: store.nearDone, alignTick: store.alignTick) { ring, clicks in
                store.turn(ring: ring, clicks: clicks)
            }
            .frame(width: size, height: size)
            SparkBurst(trigger: burst, radius: size * 0.6)
        }
        .frame(width: size, height: size)
        // After the click the lock lifts away to show the chest.
        .offset(y: store.openPhase >= .chest ? -size * 0.25 : 0)
        .scaleEffect(store.openPhase >= .chest ? 0.6 : 1)
        .opacity(store.openPhase >= .reveal ? 0 : 1)
    }

    // MARK: Chest and treasure reveal

    private func chest(width: CGFloat) -> some View {
        let opened = store.openPhase >= .reveal
        return ZStack {
            if opened {
                ArtView(name: "reveal_rays") {
                    ForEach(0..<12, id: \.self) { i in
                        Capsule().fill(Palette.gold.opacity(0.35)).frame(width: 10, height: width * 1.2)
                            .rotationEffect(.degrees(Double(i) * 15))
                    }
                }
                .frame(width: width * 1.6, height: width * 1.6)
                .rotationEffect(.degrees(raysSpin ? 360 : 0))
                .transition(.scale.combined(with: .opacity))
            }
            ArtView(name: "container_\(loc)") {
                RoundedRectangle(cornerRadius: 12).fill(Color(red: 0.45, green: 0.28, blue: 0.15))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.brass, lineWidth: 4))
                    .frame(width: width, height: width * 0.6)
            }
            .frame(width: width)
            .rotationEffect(.degrees(chestWiggle ? (store.rareReveal ? 7 : 4) : 0))
            .modifier(Breathing(amount: store.openPhase == .none ? 0.02 : 0, period: 2.8))
            if opened, let t = store.lastReward?.treasure {
                treasureBadge(t, width: width * 0.7)
                    .offset(y: -width * 0.55)
                    .transition(.scale(scale: 0.2).combined(with: .opacity))
            }
        }
        .frame(height: width * 0.8)
    }

    private func treasureBadge(_ t: TreasureID, width: CGFloat) -> some View {
        VStack(spacing: 4) {
            Circle().fill(rarityColor(t.rarity)).frame(width: width * 0.8, height: width * 0.8)
                .overlay(Text("\(t.index + 1)").font(.system(size: 28, weight: .heavy)).foregroundStyle(.white))
                .shadow(color: rarityColor(t.rarity), radius: 16)
            Text(t.rarity.rawValue.capitalized).font(.system(size: 14, weight: .heavy)).foregroundStyle(.white)
        }
    }

    // MARK: Coins flying to the HUD

    @ViewBuilder
    private func coinsFlight(geo: GeometryProxy) -> some View {
        if store.openPhase >= .coins {
            ZStack {
                ForEach(0..<GameStore.flockSize, id: \.self) { i in
                    RewardFlock(icon: "coin", color: Palette.gold, count: 1,
                                from: CGPoint(x: geo.size.width / 2 + CGFloat((i * 29) % 90 - 45), y: geo.size.height * 0.55 + CGFloat((i * 17) % 30)),
                                to: CGPoint(x: geo.size.width - 58, y: 36)) { store.coinLanded(i) }
                        .modifier(DelayAppear(delay: Double(i) * 0.06))
                }
            }
        }
    }

    // MARK: Boosters

    private var boosters: some View {
        HStack(spacing: 8) {
            boosterButton("Oil", .oil, enabled: !store.puzzle.oilTargets.isEmpty) { store.useOil() }
            boosterButton("Listen", .stethoscope, enabled: true) { store.useStethoscope() }
            boosterButton(store.secondsLeft != nil ? "+30s" : "+5", .hourglass, enabled: true) { store.useHourglass() }
            Button { store.restart() } label: {
                Text("Retry").font(.system(size: 14, weight: .bold)).frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(PlateButtonStyle())
        }
        .opacity(store.openPhase == .none ? 1 : 0)
        .hop(on: store.progress.boosters)
    }

    private func boosterButton(_ title: LocalizedStringKey, _ booster: Booster, enabled: Bool,
                               action: @escaping () -> Void) -> some View {
        let count = store.progress.count(booster)
        return Button(action: action) {
            VStack(spacing: 2) {
                Text(title).font(.system(size: 14, weight: .bold))
                Text("\(count)").font(.system(size: 12, weight: .semibold)).opacity(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(PlateButtonStyle())
        .disabled(!enabled || count == 0 || (store.puzzle.isFinished && booster != .hourglass))
        .opacity(!enabled || count == 0 ? 0.45 : 1)
    }

    // MARK: Overlays

    @ViewBuilder
    private var overlay: some View {
        if let m = store.tutorial {
            card {
                Text(LocalizedStringKey("mechanic.\(m.rawValue).title")).font(.system(size: 24, weight: .heavy, design: .rounded))
                Text(LocalizedStringKey("mechanic.\(m.rawValue).text")).font(.system(size: 16)).multilineTextAlignment(.center)
                Button("Got it") { store.tutorial = nil }.buttonStyle(PlateButtonStyle(prominent: true))
            }
        } else if store.openPhase == .card {
            winCard
        } else if store.puzzle.isOutOfMoves {
            card {
                Text(store.puzzle.timedOut ? "Time's up" : "Out of moves").font(.system(size: 24, weight: .heavy, design: .rounded))
                Button(store.secondsLeft != nil ? "+30 seconds (\(store.progress.count(.hourglass)))"
                                               : "+5 moves (\(store.progress.count(.hourglass)))") { store.useHourglass() }
                    .buttonStyle(PlateButtonStyle(prominent: true))
                    .disabled(store.progress.count(.hourglass) == 0)
                Button("Try again") { store.restart() }.buttonStyle(PlateButtonStyle())
            }
        }
    }

    private var winCard: some View {
        card {
            Text(store.config.isBoss && !store.isDaily ? "Vault cracked!" : "Unlocked!")
                .font(.system(size: 28, weight: .heavy, design: .rounded))
            if let r = store.lastReward {
                StarRow(stars: r.stars)
                Text("+\(r.coins) coins · +\(r.dice) dice").font(.system(size: 16, weight: .semibold))
                if r.treasure != nil {
                    Text(r.isNewTreasure ? (r.isGolden ? "New GOLDEN treasure!" : "New treasure for the museum!")
                                         : "Already in the collection")
                        .font(.system(size: 14)).multilineTextAlignment(.center)
                    if let set = r.completedSet {
                        Text("Set complete: \(set.rawValue)! +rubies, +1 spin").font(.system(size: 14, weight: .bold)).foregroundStyle(Palette.gold)
                    }
                }
                if r.earnedScratch { Text("Clean streak! +1 scratch ticket").font(.system(size: 14, weight: .bold)) }
                if r.eventKeys > 0 { Text("+\(r.eventKeys) event keys").font(.system(size: 14)) }
                if r.starChestReady { Text("Star chest is ready!").font(.system(size: 14, weight: .bold)).foregroundStyle(Palette.gold) }
            } else if let d = store.dailyRewards {
                Text("Daily streak: day \(store.progress.dailyStreak)").font(.system(size: 16, weight: .semibold))
                Text(d.map(RewardText.short).joined(separator: " · ")).font(.system(size: 14)).multilineTextAlignment(.center)
            }
            Button(store.isDaily ? "Back" : "Next lock") { store.next() }.buttonStyle(PlateButtonStyle(prominent: true))
                .pulsing().shineSweep()
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 12, content: content)
                .foregroundStyle(.white)
                .padding(24)
                .frame(maxWidth: 340)
                .background(RoundedRectangle(cornerRadius: 24).fill(Palette.panel))
                .padding(.horizontal, 16)
        }
        .transition(.opacity)
    }
}

func rarityColor(_ r: Rarity) -> Color {
    switch r {
    case .common: Color(red: 0.6, green: 0.45, blue: 0.3)
    case .rare: Color(red: 0.6, green: 0.7, blue: 0.85)
    case .epic: Color(red: 0.45, green: 0.3, blue: 0.7)
    case .legendary: Palette.gold
    }
}

/// Stars pop in one by one with a tick each.
struct StarRow: View {
    let stars: Int
    @State private var shown = 0

    var body: some View {
        HStack(spacing: 10) {
            ForEach(0..<3, id: \.self) { i in
                Text(i < shown ? "★" : "☆")
                    .font(.system(size: 36))
                    .foregroundStyle(i < shown ? Palette.gold : Color.white.opacity(0.4))
                    .scaleEffect(i < shown ? 1 : 0.6)
            }
        }
        .onAppear {
            for i in 0..<stars {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18 * Double(i + 1)) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { shown = i + 1 }
                    Haptics.light()
                }
            }
        }
    }
}

/// Shows its content only after a delay (staggers a flock without nesting timers in it).
struct DelayAppear: ViewModifier {
    let delay: Double
    @State private var visible = false

    func body(content: Content) -> some View {
        Group { if visible { content } }
            .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + delay) { visible = true } }
    }
}

/// One coin flying in an arc to the HUD counter.
struct CoinFlyer: View {
    let delay: Double
    let from: CGPoint
    let to: CGPoint
    @State private var go = false

    var body: some View {
        ArtView(name: "coin") { Circle().fill(Palette.gold).overlay(Circle().stroke(Color.orange, lineWidth: 2)) }
            .frame(width: 22, height: 22)
            .position(go ? to : from)
            .scaleEffect(go ? 0.7 : 1.1)
            .opacity(go ? 0 : 1)
            .onAppear {
                withAnimation(.timingCurve(0.5, -0.4, 0.7, 1, duration: 0.6).delay(delay)) { go = true }
            }
    }
}

enum RewardText {
    static func short(_ r: Reward) -> String {
        switch r {
        case .coins(let n): "+\(n) coins"
        case .rubies(let n): "+\(n) rubies"
        case .booster(let b, let n): "+\(n) \(b.rawValue)"
        case .dice(let n): "+\(n) dice"
        case .wheelSpin(let n): "+\(n) spin"
        case .scratchTicket(let n): "+\(n) ticket"
        case .skin(let id): "outfit: \(id)"
        }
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
                .fill(prominent ? Palette.brass : Color.black.opacity(0.35)))
            .foregroundStyle(.white)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.5), value: configuration.isPressed)
    }
}
