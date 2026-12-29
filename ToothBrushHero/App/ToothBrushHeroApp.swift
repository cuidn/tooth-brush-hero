import SwiftUI

@main
struct ToothBrushHeroApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .modifier(MotionPreference(forced: model.forcesReducedMotion))
                .environment(model)
                .preferredColorScheme(.light)
                .tint(Color.terracotta)
                // Warm the TTS voice lookup in the background at launch.
                .task { await model.settings.refreshVoiceAvailability() }
        }
    }
}
