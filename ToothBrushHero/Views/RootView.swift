import BrushCore
import SwiftUI

enum HomeRoute: Hashable {
    case rewards
    case settings
    case wardrobe
}

/// Identifies one full-screen session presentation. Passing the optional
/// restored record inside the item (instead of a separate @State) guarantees
/// the presented view sees the exact record that was tapped (#8).
private struct SessionRequest: Identifiable {
    let id = UUID()
    let restoring: ActiveSessionRecord?
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var sessionRequest: SessionRequest?

    var body: some View {
        NavigationStack {
            HomeView(
                onStart: {
                    // Starting fresh abandons a pending resumed session.
                    model.sessionRecovery.clearActiveSession()
                    sessionRequest = SessionRequest(restoring: nil)
                },
                onResume: { record in
                    sessionRequest = SessionRequest(restoring: record)
                },
                onDiscardResume: {
                    model.sessionRecovery.clearActiveSession()
                }
            )
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .rewards:
                    RewardsView()
                case .settings:
                    SettingsView()
                case .wardrobe:
                    WardrobeView()
                }
            }
        }
        .overlay {
            if !model.settings.onboardingCompleted {
                OnboardingView { model.settings.completeOnboarding() }
                    .transition(.opacity)
            }
        }
        .fullScreenCover(item: $sessionRequest) { request in
            SessionView(
                schedule: model.schedule,
                restoring: request.restoring,
                clock: model.clock,
                speech: model.speech,
                audio: model.audio,
                haptics: model.haptics,
                onActiveSessionChanged: { record in
                    if let record {
                        model.sessionRecovery.setActiveSession(record)
                    } else {
                        model.sessionRecovery.clearActiveSession()
                    }
                },
                completeSession: { finishDate in
                    model.rewards.completeSession(at: finishDate)
                }
            )
            .environment(model)
        }
    }
}
