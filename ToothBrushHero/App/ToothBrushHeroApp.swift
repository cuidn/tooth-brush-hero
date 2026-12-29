import SwiftUI

@main
struct ToothBrushHeroApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .modifier(MotionPreference(forced: model.forcesReducedMotion))
                .environmentObject(model)
                .preferredColorScheme(.light)
                .tint(Color.terracotta)
                // Warm the TTS voice lookup in the background at launch.
                .task { await model.refreshVoiceAvailability() }
        }
    }
}
