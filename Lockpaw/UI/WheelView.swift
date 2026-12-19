import LockpawCore
import SwiftUI

/// Fortune wheel styled as a giant safe dial. Spins ~4 s with a long ease-out, ticks on every sector it passes,
/// bounces the pointer, and bursts on the jackpot. Odds are listed below (Apple rule for random rewards).
struct WheelView: View {
    @EnvironmentObject private var store: GameStore
    @State private var angle: Double = 0
    @State private var spinning = false
    @State private var result: (index: Int, reward: Reward)?
    @State private var pointerKick = false
    @State private var burst = 0
    @State private var showOdds = false

    private let sectors = Wheel.table.entries.count
    @State private var lightStep = 0
    private let lightTimer = Timer.publish(every: 0.18, on: .main, in: .common).autoconnect()

    var body: some View {
        let spins = store.spinsAvailable()
        GeometryReader { geo in
            let size = min(geo.size.width - 32, geo.size.height * 0.5)
            VStack(spacing: 14) {
                HStack {
                    Button { store.goHub() } label: { Text("‹").font(.system(size: 24, weight: .heavy)).frame(width: 44, height: 44) }
                        .buttonStyle(PlateButtonStyle())
                    Spacer()
                    Text("Lucky Dial").font(.system(size: 24, weight: .heavy, design: .rounded))
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }
                Spacer(minLength: 0)
                ZStack {
                    rimLights(size: size)
                    wheel(size: size).rotationEffect(.degrees(angle))
                    ArtView(name: "wheel_pointer") {
                        Triangle().fill(Palette.gold).frame(width: 28, height: 34).rotationEffect(.degrees(180))
                    }
                    .frame(width: 40)
                    .rotationEffect(.degrees(pointerKick ? -14 : 0), anchor: .top)
                    .offset(y: -size / 2 - 6)
                    SparkBurst(trigger: burst, count: 24, radius: size * 0.7)
                }
                .frame(width: size, height: size)
                if let r = result, !spinning {
                    Text(RewardText.short(r.reward)).font(.system(size: 22, weight: .heavy))
                        .foregroundStyle(r.index == Wheel.jackpotIndex ? Palette.gold : .white)
                        .transition(.scale.combined(with: .opacity))
                }
                Spacer(minLength: 0)
                VStack(spacing: 8) {
                    spinButton(spins.free ? "Free spin" : "Spin (\(spins.bonus))", enabled: spins.free || spins.bonus > 0) {
                        spin(spins.free ? .free : .bonus)
                    }
                    spinButton("Watch ad for a spin (\(spins.ad))", enabled: spins.ad > 0) { spin(.ad) }
                    Button("Odds") { showOdds.toggle() }.font(.system(size: 14)).foregroundStyle(.white.opacity(0.8))
                }
            }
            .padding(16)
            .foregroundStyle(.white)
        }
        .background(Palette.bg.ignoresSafeArea())
        .overlay { if showOdds { odds } }
        .onReceive(lightTimer) { _ in lightStep += 1 }
    }

    private func wheel(size: CGFloat) -> some View {
        ZStack {
            ArtView(name: "wheel_disc") {
                ZStack {
                    ForEach(0..<sectors, id: \.self) { i in
                        Sector(index: i, count: sectors)
                            .fill([Palette.gold, Color(red: 0.75, green: 0.2, blue: 0.2), Color(red: 0.15, green: 0.5, blue: 0.5), Color(red: 0.95, green: 0.88, blue: 0.7)][i % 4])
                    }
                    Circle().stroke(Palette.brass, lineWidth: 10)
                }
            }
            // Reward labels (text stays in code; the disc art is empty by design).
            ForEach(0..<sectors, id: \.self) { i in
                Text(RewardText.short(Wheel.table.entries[i].reward))
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(.black.opacity(0.8))
                    .frame(width: size * 0.3)
                    .offset(y: -size * 0.32)
                    .rotationEffect(.degrees(Double(i) * 360 / Double(sectors)))
            }
        }
        .frame(width: size, height: size)
    }

    /// Bulbs around the rim chase while idle and flash all together on a jackpot.
    private func rimLights(size: CGFloat) -> some View {
        let n = 20
        return ZStack {
            ForEach(0..<n, id: \.self) { i in
                let on = spinning ? (i + lightStep) % 2 == 0
                    : (result?.index == Wheel.jackpotIndex && !spinning ? lightStep % 2 == 0 : (i + lightStep) % 5 == 0)
                Circle()
                    .fill(on ? Palette.gold : Color.white.opacity(0.25))
                    .frame(width: 10, height: 10)
                    .shadow(color: on ? Palette.gold : .clear, radius: 6)
                    .offset(y: -size / 2 - 14)
                    .rotationEffect(.degrees(Double(i) * 360 / Double(n)))
            }
        }
    }

    private func spinButton(_ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).frame(maxWidth: .infinity, minHeight: 52) }
            .buttonStyle(PlateButtonStyle(prominent: enabled))
            .pulsing(enabled && !spinning)
            .disabled(!enabled || spinning)
            .opacity(enabled ? 1 : 0.5)
    }

    private func spin(_ source: PlayerProgress.SpinSource) {
        guard !spinning, let r = store.spinWheel(source) else { return }
        spinning = true
        result = nil
        let base = angle - angle.truncatingRemainder(dividingBy: 360)
        let target = base + Wheel.stopAngle(index: r.index, fullTurns: 6, jitter: Double.random(in: -0.35...0.35))
        let duration = 4.2
        withAnimation(.timingCurve(0.12, 0.75, 0.15, 1, duration: duration)) { angle = target }
        scheduleTicks(from: angle, to: target, duration: duration)
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.05) {
            spinning = false
            withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) { result = r }
            burst += 1
            if r.index == Wheel.jackpotIndex { Haptics.heavy() }
            Haptics.success()
            store.syncCoins()
        }
    }

    /// Approximates the ease-out curve to tick the pointer once per sector passed (fast, then slower and slower).
    private func scheduleTicks(from start: Double, to end: Double, duration: Double) {
        let sector = 360.0 / Double(sectors)
        let total = Int((end - start) / sector)
        for k in 1...max(1, total) {
            // Inverse of a cubic ease-out: progress p = 1 - (1 - t)^3  →  t = 1 - (1 - p)^(1/3)
            let p = Double(k) / Double(total)
            let t = (1 - pow(1 - p, 1.0 / 3.0)) * duration
            DispatchQueue.main.asyncAfter(deadline: .now() + t) {
                Haptics.tick()
                withAnimation(.easeOut(duration: 0.05)) { pointerKick = true }
                withAnimation(.spring(response: 0.15, dampingFraction: 0.4).delay(0.05)) { pointerKick = false }
            }
        }
    }

    private var odds: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea().onTapGesture { showOdds = false }
            VStack(alignment: .leading, spacing: 6) {
                Text("Odds").font(.system(size: 20, weight: .heavy))
                ForEach(0..<sectors, id: \.self) { i in
                    HStack {
                        Text(RewardText.short(Wheel.table.entries[i].reward))
                        Spacer()
                        Text(String(format: "%.1f%%", Wheel.table.percent(i)))
                    }
                    .font(.system(size: 14))
                }
                Button("Close") { showOdds = false }.buttonStyle(PlateButtonStyle(prominent: true)).frame(maxWidth: .infinity)
            }
            .foregroundStyle(.white)
            .padding(20).frame(maxWidth: 320)
            .background(RoundedRectangle(cornerRadius: 20).fill(Palette.panel))
            .padding(.horizontal, 16)
        }
    }
}

struct Sector: Shape {
    let index: Int
    let count: Int

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        let step = 360.0 / Double(count)
        // Sector 0 is centred on the top.
        let start = Angle.degrees(-90 + Double(index) * step - step / 2)
        var p = Path()
        p.move(to: c)
        p.addArc(center: c, radius: r, startAngle: start, endAngle: start + .degrees(step), clockwise: false)
        p.closeSubpath()
        return p
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
