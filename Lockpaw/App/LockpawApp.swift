import SwiftUI

@main
struct LockpawApp: App {
    @StateObject private var store = GameStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
        }
    }
}

/// One screen at a time with fade transitions (no navigation stacks, no scroll).
struct RootView: View {
    @EnvironmentObject private var store: GameStore

    var body: some View {
        ZStack {
            switch store.screen {
            case .hub: HubView().transition(.opacity)
            case .play: GameView().transition(.opacity)
            case .wheel: WheelView().transition(.opacity)
            case .board: BoardView().transition(.opacity)
            case .museum: MuseumView().transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: store.screen)
    }
}
