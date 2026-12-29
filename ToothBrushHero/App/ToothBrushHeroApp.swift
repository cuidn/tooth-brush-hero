import SwiftUI

@main
struct ToothBrushHeroApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.light)
                .tint(Color.terracotta)
        }
    }
}
