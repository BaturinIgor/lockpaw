import SwiftUI

@main
struct LockpawApp: App {
    @StateObject private var store = GameStore()

    var body: some Scene {
        WindowGroup {
            GameView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
        }
    }
}
