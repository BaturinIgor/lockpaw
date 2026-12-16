import LockpawCore
import SwiftUI
import UIKit

/// The lock seen from the front. TEMPORARY placeholder drawing: when Igor's Gemini art arrives
/// (lock_<location>_face.png cut into ring images by radius, lock_<location>_body.png), each RingShape
/// is replaced by the matching ring image with the same rotation. Geometry and gestures stay.
struct LockView: View {
    let puzzle: LockPuzzle
    /// Unwrapped angle of every ring, in clicks.
    let ringTurns: [Double]
    let hint: Move?
    let onTurn: (_ ring: Int, _ clicks: Int) -> Void

    @State private var dragRing: Int?
    @State private var dragAngle: Double = 0      // radians, signed, accumulated
    @State private var lastPointAngle: Double?

    private var steps: Int { puzzle.spec.steps }
    private var clickAngle: Double { 2 * .pi / Double(steps) }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let layout = RingLayout(size: size, rings: puzzle.spec.ringCount)
            ZStack {
                Circle().fill(Color(white: 0.16))
                ForEach(0..<puzzle.spec.ringCount, id: \.self) { ring in
                    RingShape(inner: layout.inner(ring), outer: layout.outer(ring), notchWidth: layout.width * 0.8)
                        .fill(ringColor(ring), style: FillStyle(eoFill: true))
                        .overlay(linkMarks(ring: ring, layout: layout))
                        .rotationEffect(.radians(angle(of: ring)))
                        .animation(dragRing == nil ? .spring(response: 0.35, dampingFraction: 0.7) : nil, value: ringTurns)
                }
                Circle()
                    .fill(Color(white: 0.3))
                    .frame(width: layout.hub * 2, height: layout.hub * 2)
                // Guide line: where every notch must point.
                Rectangle()
                    .fill(Color.yellow.opacity(0.35))
                    .frame(width: 2, height: size / 2 - layout.hub)
                    .offset(y: -(size / 2 + layout.hub) / 2)
                    .allowsHitTesting(false)
                if puzzle.isOpen {
                    Circle().stroke(Color.yellow, lineWidth: 4)
                }
            }
            .frame(width: size, height: size)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
            .contentShape(Circle())
            .gesture(drag(center: CGPoint(x: geo.size.width / 2, y: geo.size.height / 2), layout: layout))
        }
        .aspectRatio(1, contentMode: .fit)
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

    private func ringColor(_ ring: Int) -> Color {
        if puzzle.spec.rusted.contains(ring) { return Color(red: 0.62, green: 0.33, blue: 0.16) }
        if let hint, hint.ring == ring { return Color(red: 0.95, green: 0.8, blue: 0.35) }
        let shade = 0.55 + 0.08 * Double(ring % 2)
        return Color(red: shade + 0.2, green: shade + 0.08, blue: shade - 0.25)
    }

    /// Placeholder link marks: a filled dot on the driving ring, a hollow one (square = gear) on the driven ring.
    @ViewBuilder
    private func linkMarks(ring: Int, layout: RingLayout) -> some View {
        let r = (layout.inner(ring) + layout.outer(ring)) / 2
        ZStack {
            ForEach(Array(puzzle.spec.links.enumerated()), id: \.offset) { index, link in
                let color = [Color.cyan, .green, .pink, .orange][index % 4]
                if link.from == ring {
                    mark(gear: link.isGear, filled: true, color: color, dot: layout.width * 0.35)
                        .offset(y: r)
                } else if link.to == ring {
                    mark(gear: link.isGear, filled: false, color: color, dot: layout.width * 0.35)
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
                    guard let ring = layout.ring(atDistance: (sx * sx + sy * sy).squareRoot()),
                          !puzzle.isFinished, puzzle.spec.canTurnByHand(ring) else { return }
                    dragRing = ring
                    dragAngle = 0
                    lastPointAngle = atan2(sy, sx)
                }
                guard let last = lastPointAngle else { return }
                var d = pointAngle - last
                if d > .pi { d -= 2 * .pi }
                if d < -.pi { d += 2 * .pi }
                dragAngle += d
                lastPointAngle = pointAngle
            }
            .onEnded { _ in
                guard let ring = dragRing else { return }
                let clicks = Int((dragAngle / clickAngle).rounded())
                // Fold the drag into the ring angle before clearing it, so the spring starts where the finger left it.
                dragRing = nil
                dragAngle = 0
                lastPointAngle = nil
                if clicks % steps != 0 {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    onTurn(ring, clicks)
                }
            }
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

/// An annulus with one rectangular notch cut at the top (12 o'clock).
struct RingShape: Shape {
    let inner: CGFloat
    let outer: CGFloat
    let notchWidth: CGFloat

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        p.addEllipse(in: CGRect(x: c.x - outer, y: c.y - outer, width: outer * 2, height: outer * 2))
        p.addEllipse(in: CGRect(x: c.x - inner, y: c.y - inner, width: inner * 2, height: inner * 2))
        // Even-odd fill: the notch rectangle punches a hole through the ring.
        p.addRect(CGRect(x: c.x - notchWidth / 2, y: c.y - outer - 1, width: notchWidth, height: outer - inner + 1))
        return p
    }
}
