import LockpawCore
import SwiftUI

/// The collection: one location page at a time (arrows, no scroll), 9 display cases, visitors, tips jar.
struct MuseumView: View {
    @EnvironmentObject private var store: GameStore
    @State private var page = 0
    @State private var tips: Int?

    var body: some View {
        let p = store.progress
        let loc = Location.allCases[page]
        let owned = Set(p.ownedTreasures(in: loc))
        GeometryReader { geo in
            VStack(spacing: 12) {
                HStack {
                    Button { store.goHub() } label: { Text("‹").font(.system(size: 24, weight: .heavy)).frame(width: 44, height: 44) }
                        .buttonStyle(PlateButtonStyle())
                    Spacer()
                    Text(loc.rawValue.capitalized).font(.system(size: 22, weight: .heavy, design: .rounded))
                    Spacer()
                    Text("\(owned.count)/9").font(.system(size: 16, weight: .bold)).frame(width: 44)
                }
                let cell = (geo.size.width - 32 - 16) / 3
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(0..<3, id: \.self) { row in
                        GridRow {
                            ForEach(0..<3, id: \.self) { col in
                                let t = TreasureID(location: loc, index: row * 3 + col)
                                showcase(t, owned: owned.contains(t), golden: p.goldenTreasures.contains(t), size: cell)
                            }
                        }
                    }
                }
                HStack(spacing: 8) {
                    Button("‹ Prev") { withAnimation { page = (page + Location.allCases.count - 1) % Location.allCases.count } }
                        .buttonStyle(PlateButtonStyle())
                    Button("Next ›") { withAnimation { page = (page + 1) % Location.allCases.count } }
                        .buttonStyle(PlateButtonStyle())
                }
                Text("Visitors: " + Museum.visitorsPresent(treasures: p.treasures.count).joined(separator: ", "))
                    .font(.system(size: 13)).multilineTextAlignment(.center).opacity(0.85)
                Button { tips = store.collectTips(); Sfx.play("coin") } label: {
                    Text("Collect tips (\(p.pendingTips(now: store.now)))").frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(PlateButtonStyle(prominent: p.pendingTips(now: store.now) > 0))
                .pulsing(p.pendingTips(now: store.now) > 0)
                Spacer(minLength: 0)
            }
            .padding(16)
            .foregroundStyle(.white)
        }
        .background(ArtView(name: "bg_museum") { Palette.bg }.scaledToFill().ignoresSafeArea())
        .overlay {
            if let t = tips, t > 0 { RewardPopup(title: "Tips", lines: ["+\(t) coins"]) { tips = nil } }
        }
        .onAppear { page = Location.allCases.firstIndex(of: World.location(forLevel: store.progress.level)) ?? 0 }
    }

    private func showcase(_ t: TreasureID, owned: Bool, golden: Bool, size: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.35))
            RoundedRectangle(cornerRadius: 12).stroke(rarityColor(t.rarity), lineWidth: owned ? 3 : 1)
            if owned {
                // treasures_<location>.png is a 3x3 sheet; the cutter will save treasure_<location>_<index>.png.
                ArtView(name: "treasure_\(t.location.rawValue)_\(t.index)\(golden ? "_gold" : "")") {
                    Circle().fill(golden ? Palette.gold : rarityColor(t.rarity)).padding(size * 0.2)
                }
                .padding(6)
            } else {
                Text("?").font(.system(size: 28, weight: .heavy)).opacity(0.4)
            }
        }
        .frame(width: size, height: size)
        // Owned rare pieces catch the light; the legendary one also breathes.
        .modifier(OwnedShine(active: owned && t.rarity >= .rare, breathe: owned && t.rarity == .legendary))
    }
}

private struct OwnedShine: ViewModifier {
    let active: Bool
    let breathe: Bool

    func body(content: Content) -> some View {
        if active {
            content.shineSweep(every: breathe ? 2.5 : 4.5).breathing(breathe ? 0.03 : 0, period: 2.2)
        } else {
            content
        }
    }
}
