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
    @EnvironmentObject private var model: AppModel
    @State private var sessionRequest: SessionRequest?

    var body: some View {
        NavigationStack {
            HomeView(
                onStart: {
                    // Starting fresh abandons a pending resumed session.
                    model.clearActiveSession()
                    sessionRequest = SessionRequest(restoring: nil)
                },
                onResume: { record in
                    sessionRequest = SessionRequest(restoring: record)
                },
                onDiscardResume: {
                    model.clearActiveSession()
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
            if !model.progress.onboardingCompleted {
                OnboardingView { model.completeOnboarding() }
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
                        model.setActiveSession(record)
                    } else {
                        model.clearActiveSession()
                    }
                },
                completeSession: { finishDate in
                    model.completeSession(at: finishDate)
                }
            )
            .environmentObject(model)
        }
    }
}
