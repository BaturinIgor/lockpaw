import SwiftUI
import UIKit

/// Loads Igor's Gemini art from Resources/Art by file name. Until a file exists the placeholder is shown,
/// so screens work now and pick the art up automatically when the PNG is dropped in.
enum Art {
    private static var cache: [String: UIImage] = [:]

    static func image(_ name: String) -> UIImage? {
        if let hit = cache[name] { return hit }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Art"),
              let img = UIImage(contentsOfFile: url.path) else { return nil }
        cache[name] = img
        return img
    }
}

/// An art image with a placeholder fallback.
struct ArtView<Placeholder: View>: View {
    let name: String
    @ViewBuilder let placeholder: () -> Placeholder

    var body: some View {
        if let img = Art.image(name) {
            Image(uiImage: img).resizable().interpolation(.high).scaledToFit()
        } else {
            placeholder()
        }
    }
}

enum Haptics {
    static func tick() { UISelectionFeedbackGenerator().selectionChanged() }
    static func light() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func medium() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func heavy() { UIImpactFeedbackGenerator(style: .heavy).impactOccurred() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}

/// Palette for placeholders only (warm shop tones from the style anchor).
enum Palette {
    static let bg = Color(red: 0.16, green: 0.11, blue: 0.08)
    static let panel = Color(red: 0.27, green: 0.19, blue: 0.13)
    static let brass = Color(red: 0.85, green: 0.66, blue: 0.3)
    static let gold = Color(red: 0.98, green: 0.8, blue: 0.3)
    static let rust = Color(red: 0.62, green: 0.33, blue: 0.16)
    static let ice = Color(red: 0.6, green: 0.85, blue: 1)
}

/// A one-shot burst of sparks (placeholder for the VFX sheets). Re-runs whenever `trigger` changes.
struct SparkBurst: View {
    var trigger: Int
    var count = 14
    var color = Palette.gold
    var radius: CGFloat = 140
    @State private var fired = false

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { i in
                let a = Double(i) / Double(count) * 2 * .pi + Double(trigger)
                Circle()
                    .fill(color)
                    .frame(width: i % 3 == 0 ? 10 : 6, height: i % 3 == 0 ? 10 : 6)
                    .offset(x: fired ? cos(a) * radius * (0.6 + Double(i % 4) * 0.15) : 0,
                            y: fired ? sin(a) * radius * (0.6 + Double(i % 4) * 0.15) : 0)
                    .opacity(fired ? 0 : 1)
                    .scaleEffect(fired ? 0.3 : 1)
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _ in
            fired = false
            withAnimation(.easeOut(duration: 0.7)) { fired = true }
        }
    }
}
