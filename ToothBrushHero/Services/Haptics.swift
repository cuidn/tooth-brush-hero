import UIKit

/// Abstraction over haptic feedback (#17) so session orchestration can be
/// verified without UIKit feedback generators.
@MainActor
protocol HapticFeedback: AnyObject {
    func button()
    func zoneChange()
    func success()
}

/// Production implementation backed by UIKit feedback generators.
@MainActor
final class SystemHaptics: HapticFeedback {
    func button() {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.prepare()
        generator.impactOccurred()
    }

    func zoneChange() {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.prepare()
        generator.impactOccurred()
    }

    func success() {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
    }
}
