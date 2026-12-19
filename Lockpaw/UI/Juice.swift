import AVFoundation
import SwiftUI

// «Живая игра»: shared effects on top of the art. Everything here is decoration only; game rules never wait for it.

/// Slow "breathing" scale, for idle characters and objects that invite a tap.
struct Breathing: ViewModifier {
    var amount: CGFloat = 0.03
    var period: Double = 2.4
    @State private var on = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: on ? 1 + amount * 0.5 : 1, y: on ? 1 + amount : 1, anchor: .bottom)
            .onAppear { withAnimation(.easeInOut(duration: period / 2).repeatForever()) { on = true } }
    }
}

/// Soft pulse for the main call-to-action (Play, Spin, Roll).
struct Pulsing: ViewModifier {
    var active = true
    @State private var on = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(active && on ? 1.045 : 1)
            .shadow(color: Palette.gold.opacity(active && on ? 0.6 : 0), radius: 12)
            .onAppear { withAnimation(.easeInOut(duration: 0.8).repeatForever()) { on = true } }
    }
}

/// A diagonal light streak that sweeps across the content every few seconds (brass, gold, buttons).
struct ShineSweep: ViewModifier {
    var every: Double = 3.5
    @State private var x: CGFloat = -1.2

    func body(content: Content) -> some View {
        content.overlay {
            GeometryReader { g in
                LinearGradient(colors: [.clear, .white.opacity(0.45), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: g.size.width * 0.35)
                    .rotationEffect(.degrees(20))
                    .offset(x: x * g.size.width)
                    .blendMode(.plusLighter)
            }
            .mask(content)
            .allowsHitTesting(false)
        }
        .onAppear { loop() }
    }

    private func loop() {
        x = -1.2
        withAnimation(.easeInOut(duration: 0.9)) { x = 1.2 }
        DispatchQueue.main.asyncAfter(deadline: .now() + every) { loop() }
    }
}

/// Hops (squash, jump, land) every time `value` changes: counters, badges, the gift button.
struct HopOnChange<V: Equatable>: ViewModifier {
    let value: V
    @State private var up = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: up ? 0.92 : 1, y: up ? 1.12 : 1, anchor: .bottom)
            .offset(y: up ? -6 : 0)
            .onChange(of: value) { _ in
                withAnimation(.spring(response: 0.12, dampingFraction: 0.5)) { up = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.45)) { up = false }
                }
            }
    }
}

/// An idle wobble now and then, for things that want to be tapped (a ready chest, a badge).
struct Wobble: ViewModifier {
    var active = true
    @State private var angle = 0.0

    func body(content: Content) -> some View {
        content.rotationEffect(.degrees(angle)).onAppear { loop() }
    }

    private func loop() {
        guard active else { return }
        for (i, a) in [-7.0, 6, -4, 2, 0].enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.07 * Double(i)) {
                withAnimation(.easeInOut(duration: 0.07)) { angle = a }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Double.random(in: 2.2...3.6)) { loop() }
    }
}

extension View {
    func breathing(_ amount: CGFloat = 0.03, period: Double = 2.4) -> some View { modifier(Breathing(amount: amount, period: period)) }
    func pulsing(_ active: Bool = true) -> some View { modifier(Pulsing(active: active)) }
    func shineSweep(every: Double = 3.5) -> some View { modifier(ShineSweep(every: every)) }
    func hop<V: Equatable>(on value: V) -> some View { modifier(HopOnChange(value: value)) }
    func wobble(_ active: Bool = true) -> some View { modifier(Wobble(active: active)) }
}

/// Confetti that bursts up from a point and falls with flutter. Re-fires when `trigger` changes.
struct Confetti: View {
    var trigger: Int
    var count = 40
    @State private var t: CGFloat = 0
    @State private var seeds: [(dx: CGFloat, up: CGFloat, spin: Double, color: Color, w: CGFloat)] = []

    var body: some View {
        ZStack {
            ForEach(seeds.indices, id: \.self) { i in
                let s = seeds[i]
                RoundedRectangle(cornerRadius: 1.5).fill(s.color)
                    .frame(width: s.w, height: s.w * 0.45)
                    .rotation3DEffect(.degrees(s.spin * Double(t)), axis: (x: 1, y: 0.3, z: 0.6))
                    // Up fast, then gravity: y = -up*t + 520*t^2
                    .offset(x: s.dx * t, y: -s.up * t + 520 * t * t)
                    .opacity(t < 0.85 ? 1 : Double((1 - t) / 0.15))
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _ in fire() }
    }

    private func fire() {
        let colors: [Color] = [Palette.gold, .red, .orange, Color(red: 0.3, green: 0.8, blue: 0.9), .green, .white]
        seeds = (0..<count).map { _ in
            (CGFloat.random(in: -220...220), CGFloat.random(in: 380...620), Double.random(in: 360...1080),
             colors.randomElement()!, CGFloat.random(in: 8...13))
        }
        t = 0
        withAnimation(.linear(duration: 1.6)) { t = 1 }
    }
}

/// A flock of reward icons flying in staggered arcs from `from` to `to`, each landing pinging the counter.
struct RewardFlock: View {
    let icon: String
    let color: Color
    let count: Int
    let from: CGPoint
    let to: CGPoint
    var onLand: () -> Void = {}

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { i in
                FlockItem(icon: icon, color: color, delay: Double(i) * 0.05,
                          from: CGPoint(x: from.x + CGFloat((i * 37) % 70 - 35), y: from.y + CGFloat((i * 53) % 40 - 20)),
                          to: to, onLand: onLand)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct FlockItem: View {
    let icon: String
    let color: Color
    let delay: Double
    let from: CGPoint
    let to: CGPoint
    let onLand: () -> Void
    @State private var phase = 0   // 0 burst out, 1 hang, 2 fly home, 3 landed (hidden)

    var body: some View {
        ArtView(name: icon) { Circle().fill(color).overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 2)) }
            .frame(width: 24, height: 24)
            .scaleEffect(phase == 0 ? 0.2 : (phase == 1 ? 1.15 : 0.75))
            .position(phase >= 2 ? to : from)
            .opacity(phase == 3 ? 0 : 1)
            .onAppear {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.5).delay(delay)) { phase = 1 }
                DispatchQueue.main.asyncAfter(deadline: .now() + delay + 0.3) {
                    withAnimation(.timingCurve(0.55, -0.35, 0.75, 1, duration: 0.5)) { phase = 2 }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + delay + 0.8) { phase = 3; onLand(); Haptics.tick() }
            }
    }
}

/// Sparks that shoot from a point, used when a notch clicks into place.
struct NotchSparks: View {
    var trigger: Int
    @State private var go = false

    var body: some View {
        ZStack {
            ForEach(0..<8, id: \.self) { i in
                let a = -Double.pi / 2 + (Double(i) - 3.5) * 0.28
                Capsule().fill(i % 2 == 0 ? Palette.gold : .white)
                    .frame(width: 3, height: go ? 4 : 12)
                    .rotationEffect(.radians(a + .pi / 2))
                    .offset(x: go ? cos(a) * 46 : 0, y: go ? sin(a) * 46 : 0)
                    .opacity(go ? 0 : 1)
            }
        }
        .allowsHitTesting(false)
        .onAppear { fire() }
        .onChange(of: trigger) { _ in fire() }
    }

    private func fire() {
        go = false
        DispatchQueue.main.async { withAnimation(.easeOut(duration: 0.45)) { go = true } }
    }
}

/// Sound effects from Resources/Audio (licensed files, to be added). Missing files are silent.
/// `pitch` in semitones lets the ring clicks climb as more notches line up.
@MainActor
enum Sfx {
    private static let engine = AVAudioEngine()
    private static var buffers: [String: AVAudioPCMBuffer] = [:]
    private static var started = false

    static func play(_ name: String, pitch: Float = 0, volume: Float = 1) {
        guard let buffer = buffer(name) else { return }
        if !started {
            try? AVAudioSession.sharedInstance().setCategory(.ambient)
            started = true
        }
        let player = AVAudioPlayerNode()
        let shift = AVAudioUnitTimePitch()
        shift.pitch = pitch * 100
        engine.attach(player)
        engine.attach(shift)
        engine.connect(player, to: shift, format: buffer.format)
        engine.connect(shift, to: engine.mainMixerNode, format: buffer.format)
        if !engine.isRunning { try? engine.start() }
        player.volume = volume
        player.scheduleBuffer(buffer) {
            DispatchQueue.main.async { engine.detach(player); engine.detach(shift) }
        }
        player.play()
    }

    private static func buffer(_ name: String) -> AVAudioPCMBuffer? {
        if let b = buffers[name] { return b }
        let exts = ["caf", "wav", "m4a", "mp3"]
        guard let url = exts.lazy.compactMap({ Bundle.main.url(forResource: name, withExtension: $0, subdirectory: "Audio") }).first,
              let file = try? AVAudioFile(forReading: url),
              let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: b)) != nil else { return nil }
        buffers[name] = b
        return b
    }
}
