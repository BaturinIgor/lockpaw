import LockpawCore
import SwiftUI

/// Home: the raccoon in the shop, a big Play button and the meta doors. Badges show what is waiting.
struct HubView: View {
    @EnvironmentObject private var store: GameStore
    @State private var chestRewards: [Reward]?
    @State private var scratch: PlayerProgress.ScratchResult?
    @State private var bob = false
    @State private var poke = 0

    var body: some View {
        let p = store.progress
        let spins = store.spinsAvailable()
        GeometryReader { geo in
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    pill("Coins", "\(store.shownCoins)").hop(on: store.shownCoins)
                    pill("Rubies", "\(p.rubies)").hop(on: p.rubies)
                    pill("Stars", "\(p.totalStars)").hop(on: p.totalStars)
                }
                ArtView(name: "raccoon_\(p.equippedSkin == "classic" ? "master" : "skin_\(p.equippedSkin)")") {
                    Circle().fill(Palette.brass.opacity(0.4)).overlay(Text("Raccoon").font(.system(size: 14)))
                }
                .frame(height: geo.size.height * 0.3)
                .breathing(0.035, period: 2.6)
                .offset(y: bob ? -4 : 0)
                .onAppear { withAnimation(.easeInOut(duration: 1.6).repeatForever()) { bob = true } }
                .onTapGesture { Haptics.light(); Sfx.play("pop"); poke += 1 }
                .hop(on: poke)

                Button { store.playStory() } label: {
                    VStack(spacing: 2) {
                        Text("Play").font(.system(size: 28, weight: .heavy, design: .rounded))
                        Text("Level \(p.level) · \(World.location(forLevel: p.level).rawValue.capitalized)")
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 76)
                }
                .buttonStyle(PlateButtonStyle(prominent: true))
                .shineSweep(every: 3)
                .pulsing()

                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    GridRow {
                        door("Wheel", badge: spins.free || spins.bonus > 0) { store.screen = .wheel }
                        door("Museum Tour", badge: p.dice > 0, note: "\(p.dice) dice") { store.screen = .board }
                    }
                    GridRow {
                        door("Daily lock", badge: p.dailyAvailable(day: GameStore.today),
                             note: "day \(p.nextDailyStreak(day: GameStore.today))") { store.playDaily() }
                        door("Museum", badge: p.pendingTips(now: store.now) > 0,
                             note: "\(p.treasures.count)/\(Location.allCases.count * 9)") { store.screen = .museum }
                    }
                    GridRow {
                        door("Star chest", badge: p.starChestReady,
                             note: "\(p.totalStars % StarChest.starsPerChest)/\(StarChest.starsPerChest)") {
                            chestRewards = store.openStarChest(); store.syncCoins()
                        }
                        door("Scratch", badge: p.scratchTickets > 0, note: "\(p.scratchTickets)") {
                            scratch = store.scratch(); store.syncCoins()
                        }
                    }
                }
                if let e = p.event {
                    Button { _ = store.claimEvent(); store.syncCoins() } label: {
                        Text("\(e.kind.rawValue.capitalized) event · \(e.keys) keys · step \(EventTrack.stepsReached(keys: e.keys))/10")
                            .font(.system(size: 14, weight: .bold)).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(PlateButtonStyle())
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .foregroundStyle(.white)
        }
        .background(ArtView(name: "bg_museum") { Palette.bg }.scaledToFill().ignoresSafeArea())
        .overlay { rewardsOverlay }
    }

    private func pill(_ t: LocalizedStringKey, _ v: String) -> some View {
        VStack(spacing: 0) {
            Text(t).font(.system(size: 12)).opacity(0.7)
            Text(v).font(.system(size: 18, weight: .heavy, design: .rounded)).monospacedDigit()
        }
        .frame(maxWidth: .infinity).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.35)))
    }

    private func door(_ title: LocalizedStringKey, badge: Bool, note: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(title).font(.system(size: 16, weight: .bold))
                if let note { Text(note).font(.system(size: 12)).opacity(0.75) }
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .overlay(alignment: .topTrailing) {
                if badge { Circle().fill(Color.red).frame(width: 14, height: 14).offset(x: -6, y: 6).pulsing() }
            }
        }
        .buttonStyle(PlateButtonStyle())
        .wobble(badge)
        .hop(on: note)
    }

    @ViewBuilder
    private var rewardsOverlay: some View {
        if let r = chestRewards {
            RewardPopup(title: "Star chest", lines: r.map(RewardText.short)) { chestRewards = nil }
        } else if let s = scratch {
            ScratchPopup(result: s) { scratch = nil }
        }
    }
}

/// Generic reward popup: items pop in one by one.
struct RewardPopup: View {
    let title: String
    let lines: [String]
    let onClose: () -> Void
    @State private var shown = 0
    @State private var burst = 0

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 12) {
                Text(title).font(.system(size: 26, weight: .heavy, design: .rounded))
                ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                    Text(line).font(.system(size: 18, weight: .bold))
                        .scaleEffect(i < shown ? 1 : 0.3).opacity(i < shown ? 1 : 0)
                }
                Button("Collect", action: onClose).buttonStyle(PlateButtonStyle(prominent: true))
            }
            .foregroundStyle(.white)
            .padding(24).frame(maxWidth: 340)
            .background(RoundedRectangle(cornerRadius: 24).fill(Palette.panel))
            .padding(.horizontal, 16)
            SparkBurst(trigger: burst)
            Confetti(trigger: burst)
        }
        .onAppear {
            burst += 1
            Sfx.play("reveal")
            Haptics.success()
            for i in 0..<lines.count {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2 * Double(i + 1)) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { shown = i + 1 }
                    Haptics.light()
                    Sfx.play("pop", pitch: Float(i * 2))
                }
            }
        }
    }
}

/// Scratch ticket: drag over each window to reveal it; the prize shows when all three are open.
struct ScratchPopup: View {
    let result: PlayerProgress.ScratchResult
    let onClose: () -> Void
    @State private var revealed: Set<Int> = []

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("Scratch ticket").font(.system(size: 24, weight: .heavy, design: .rounded))
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { i in
                        ZStack {
                            RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.12))
                            Text(RewardText.short(result.windows[i])).font(.system(size: 13, weight: .bold))
                                .multilineTextAlignment(.center).padding(4)
                            if !revealed.contains(i) {
                                RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.75))
                                    .transition(.scale(scale: 1.3).combined(with: .opacity))
                            }
                        }
                        .frame(height: 90)
                        .gesture(DragGesture(minimumDistance: 2).onChanged { _ in
                            guard !revealed.contains(i) else { return }
                            Haptics.tick()
                            withAnimation(.easeOut(duration: 0.35)) { _ = revealed.insert(i) }
                        })
                    }
                }
                if revealed.count == 3 {
                    Text("You win: " + result.prize.map(RewardText.short).joined(separator: " + "))
                        .font(.system(size: 16, weight: .heavy)).foregroundStyle(Palette.gold)
                    Button("Collect", action: onClose).buttonStyle(PlateButtonStyle(prominent: true))
                } else {
                    Text("Rub the silver windows").font(.system(size: 14)).opacity(0.8)
                }
            }
            .foregroundStyle(.white)
            .padding(24).frame(maxWidth: 340)
            .background(RoundedRectangle(cornerRadius: 24).fill(Palette.panel))
            .padding(.horizontal, 16)
        }
    }
}
