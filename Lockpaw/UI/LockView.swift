import LockpawCore
import SwiftUI
import UIKit

/// The lock seen from the front. Each ring is a slice of lock_<location>_face.png cut by radius (an annulus mask),
/// rotated by code. While that art is missing a placeholder ring is drawn. Gestures and timing stay the same.
struct LockView: View {
    let puzzle: LockPuzzle
    /// Unwrapped angle of every ring, in clicks.
    let ringTurns: [Double]
    let hint: Move?
    let faceArt: String
    let openPhase: OpenPhase
    let justAligned: Set<Int>
    var nearDone = false
    var alignTick = 0
    let onTurn: (_ ring: Int, _ clicks: Int) -> Void

    @State private var dragRing: Int?
    @State private var dragAngle: Double = 0      // radians, signed, accumulated
    @State private var lastPointAngle: Double?
    @State private var lastTickClick = 0
    @State private var hintPulse = false
    @State private var shake: CGFloat = 0
    @State private var thud = false

    private var steps: Int { puzzle.spec.steps }
    private var clickAngle: Double { 2 * .pi / Double(steps) }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let layout = RingLayout(size: size, rings: puzzle.spec.ringCount)
            ZStack {
                // One move left: a warm glow breathes around the lock.
                Circle()
                    .stroke(Palette.gold, lineWidth: 6)
                    .blur(radius: 8)
                    .opacity(nearDone ? (hintPulse ? 0.9 : 0.4) : 0)
                    .scaleEffect(1.03)
                Circle().fill(Color(white: 0.14))
                ForEach(0..<puzzle.spec.ringCount, id: \.self) { ring in
                    ringView(ring, layout: layout, size: size)
                }
                Circle()
                    .fill(Color(white: 0.3))
                    .frame(width: layout.hub * 2, height: layout.hub * 2)
                // Guide line: where every notch must point. Lights up on the "aligned" phase.
                Capsule()
                    .fill(openPhase >= .aligned ? Palette.gold : Color.yellow.opacity(0.3))
                    .frame(width: openPhase >= .aligned ? 6 : 2, height: size / 2 - layout.hub)
                    .shadow(color: openPhase >= .aligned ? Palette.gold : .clear, radius: 10)
                    .offset(y: -(size / 2 + layout.hub) / 2)
                    .allowsHitTesting(false)
                // Sparks where the notch landed, at the top of the ring that just aligned.
                ForEach(Array(justAligned), id: \.self) { ring in
                    NotchSparks(trigger: alignTick)
                        .offset(y: -(layout.inner(ring) + layout.outer(ring)) / 2)
                }
            }
            .frame(width: size, height: size)
            .scaleEffect(openPhase == .click ? 1.07 : (thud ? 0.985 : 1))
            .offset(x: shake)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
            .contentShape(Circle())
            .gesture(drag(center: CGPoint(x: geo.size.width / 2, y: geo.size.height / 2), layout: layout))
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear { withAnimation(.easeInOut(duration: 0.6).repeatForever()) { hintPulse = true } }
    }

    @ViewBuilder
    private func ringView(_ ring: Int, layout: RingLayout, size: CGFloat) -> some View {
        let annulus = RingShape(inner: layout.inner(ring), outer: layout.outer(ring), notchWidth: 0)
        let isHint = hint?.ring == ring
        ZStack {
            if let img = Art.image(faceArt) {
                Image(uiImage: img).resizable().scaledToFit().frame(width: size, height: size)
                    .mask(annulus.fill(style: FillStyle(eoFill: true)))
            } else {
                RingShape(inner: layout.inner(ring), outer: layout.outer(ring), notchWidth: layout.width * 0.8)
                    .fill(placeholderColor(ring), style: FillStyle(eoFill: true))
            }
            if puzzle.spec.doubleNotch.contains(ring) {
                notchMark(layout: layout, ring: ring).rotationEffect(.degrees(180))
            }
            if puzzle.spec.dark.contains(ring) { darkCover(ring: ring, layout: layout) }
            if puzzle.isFrozen(ring) {
                annulus.fill(Palette.ice.opacity(0.55), style: FillStyle(eoFill: true))
            }
            if puzzle.spec.rusted.contains(ring) {
                annulus.fill(Palette.rust.opacity(0.45), style: FillStyle(eoFill: true))
            }
            if puzzle.isCracked(ring) {
                annulus.stroke(Color.white.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [4, 6]))
            }
            if isHint {
                annulus.stroke(Palette.gold, lineWidth: hintPulse ? 5 : 2)
            }
            if justAligned.contains(ring) || openPhase >= .aligned {
                notchMark(layout: layout, ring: ring).foregroundStyle(Palette.gold).shadow(color: Palette.gold, radius: 8)
            }
            linkMarks(ring: ring, layout: layout)
        }
        .frame(width: size, height: size)
        .rotationEffect(.radians(angle(of: ring)))
        .animation(dragRing == nil ? .spring(response: 0.35, dampingFraction: 0.62) : nil, value: ringTurns)
    }

    /// A dark ring hides its notch unless it points within one click of the top.
    @ViewBuilder
    private func darkCover(ring: Int, layout: RingLayout) -> some View {
        let p = puzzle.positions[ring]
        let near = p == 0 || p == 1 || p == steps - 1
        RingShape(inner: layout.inner(ring), outer: layout.outer(ring), notchWidth: 0)
            .fill(Color.black.opacity(near ? 0.25 : 0.85), style: FillStyle(eoFill: true))
            .animation(.easeInOut(duration: 0.3), value: near)
    }

    private func notchMark(layout: RingLayout, ring: Int) -> some View {
        Rectangle()
            .frame(width: layout.width * 0.8, height: layout.outer(ring) - layout.inner(ring))
            .offset(y: -(layout.inner(ring) + layout.outer(ring)) / 2)
    }

    /// Current angle of a ring in radians, including a live drag and what it drags along.
    private func angle(of ring: Int) -> Double {
        var a = ringTurns[ring] * clickAngle
        if let r = dragRing {
            if r == ring { a += dragAngle }
            for link in puzzle.spec.links(from: r) where link.to == ring { a += Double(link.factor) * dragAngle }
        }
        return a
    }

    private func placeholderColor(_ ring: Int) -> Color {
        let shade = 0.55 + 0.08 * Double(ring % 2)
        return Color(red: shade + 0.2, green: shade + 0.08, blue: shade - 0.25)
    }

    /// Placeholder link marks until mech_overlays.png: a filled dot on the driving ring, hollow on the driven ring,
    /// square = gear (opposite direction).
    @ViewBuilder
    private func linkMarks(ring: Int, layout: RingLayout) -> some View {
        let r = (layout.inner(ring) + layout.outer(ring)) / 2
        ZStack {
            ForEach(Array(puzzle.spec.links.enumerated()), id: \.offset) { index, link in
                let color = [Color.cyan, .green, .orange, .purple][index % 4]
                if link.from == ring || link.to == ring {
                    mark(gear: link.isGear, filled: link.from == ring, color: color, dot: layout.width * 0.35)
                        .offset(y: r)
                }
            }
        }
    }

    @ViewBuilder
    private func mark(gear: Bool, filled: Bool, color: Color, dot: CGFloat) -> some View {
        if gear {
            RoundedRectangle(cornerRadius: 2)
                .strokeBorder(color, lineWidth: 3)
                .background(RoundedRectangle(cornerRadius: 2).fill(filled ? color : .clear))
                .frame(width: dot, height: dot)
        } else {
            Circle()
                .strokeBorder(color, lineWidth: 3)
                .background(Circle().fill(filled ? color : .clear))
                .frame(width: dot, height: dot)
        }
    }

    private func drag(center: CGPoint, layout: RingLayout) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let dx = value.location.x - center.x, dy = value.location.y - center.y
                let pointAngle = atan2(dy, dx)
                if dragRing == nil {
                    let sx = value.startLocation.x - center.x, sy = value.startLocation.y - center.y
                    guard let ring = layout.ring(atDistance: (sx * sx + sy * sy).squareRoot()), !puzzle.isFinished else { return }
                    guard puzzle.canTurn(ring) else { refuse(); return }
                    dragRing = ring
                    dragAngle = 0
                    lastTickClick = 0
                    lastPointAngle = atan2(sy, sx)
                }
                guard let last = lastPointAngle else { return }
                var d = pointAngle - last
                if d > .pi { d -= 2 * .pi }
                if d < -.pi { d += 2 * .pi }
                dragAngle += d
                lastPointAngle = pointAngle
                // A detent tick for every click the ring passes.
                let click = Int((dragAngle / clickAngle).rounded())
                if click != lastTickClick { lastTickClick = click; Haptics.tick(); Sfx.play("click", volume: 0.35) }
            }
            .onEnded { _ in
                guard let ring = dragRing else { return }
                let clicks = Int((dragAngle / clickAngle).rounded())
                dragRing = nil
                dragAngle = 0
                lastPointAngle = nil
                if clicks % steps != 0 {
                    Haptics.medium()
                    onTurn(ring, clicks)
                    withAnimation(.spring(response: 0.1, dampingFraction: 0.5)) { thud = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.4)) { thud = false }
                    }
                }
            }
    }

    /// Frozen, rusted or cracked ring: a short "no" shake.
    private func refuse() {
        guard shake == 0 else { return }
        Haptics.light()
        withAnimation(.spring(response: 0.08, dampingFraction: 0.2)) { shake = 8 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { withAnimation(.spring()) { shake = 0 } }
    }
}

/// Ring radii inside a lock of a given size. Ring 0 is the innermost.
struct RingLayout {
    let size: CGFloat
    let rings: Int

    var radius: CGFloat { size / 2 }
    var hub: CGFloat { radius * 0.2 }
    var width: CGFloat { (radius - hub) / CGFloat(rings) }
    func inner(_ ring: Int) -> CGFloat { hub + CGFloat(ring) * width + 1.5 }
    func outer(_ ring: Int) -> CGFloat { hub + CGFloat(ring + 1) * width - 1.5 }

    func ring(atDistance d: CGFloat) -> Int? {
        guard d >= hub, d <= radius + 12 else { return nil }
        return min(rings - 1, Int((d - hub) / width))
    }
}

/// An annulus, optionally with one rectangular notch cut at the top (12 o'clock).
struct RingShape: Shape {
    let inner: CGFloat
    let outer: CGFloat
    let notchWidth: CGFloat

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        p.addEllipse(in: CGRect(x: c.x - outer, y: c.y - outer, width: outer * 2, height: outer * 2))
        p.addEllipse(in: CGRect(x: c.x - inner, y: c.y - inner, width: inner * 2, height: inner * 2))
        if notchWidth > 0 {
            // Even-odd fill: the notch rectangle punches a hole through the ring.
            p.addRect(CGRect(x: c.x - notchWidth / 2, y: c.y - outer - 1, width: notchWidth, height: outer - inner + 1))
        }
        return p
    }
}
