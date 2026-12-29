import BrushCore
import Combine
import SwiftUI

/// Parental gate: a small multiplication question before settings can be
/// changed. Wrong answers are throttled (#21): after three failures the gate
/// locks for 30 s, then 60 s, then 300 s, and the question stays the same
/// during the lockout. The guard state is persisted by `AppModel`, so
/// killing the app does not reset the counter.
///
/// Typography follows Dynamic Type (#9); at accessibility sizes the answer
/// field and the "Next" button stack vertically so nothing clips.
struct ParentGateView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let onUnlock: () -> Void

    @State private var challenge = ParentGate.randomChallenge()
    @State private var input = ""
    @State private var showError = false
    @State private var lockRemaining: TimeInterval = 0
    @FocusState private var answerFocused: Bool

    private let lockTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var locked: Bool { lockRemaining > 0 }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 18) {
                    Spacer(minLength: 24)

                    ZStack {
                        Circle()
                            .fill(Color.terracotta.opacity(0.12))
                            .frame(width: 96, height: 96)
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 42, weight: .bold))
                            .foregroundStyle(Color.terracotta)
                    }
                    .accessibilityHidden(true)

                    Text("Parent area")
                        .scaledFont(30, weight: .heavy, design: .rounded, maxScale: 1.6)
                        .foregroundStyle(Color.ink)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("parentGateTitle")

                    Text("Please solve this task so only adults can change the settings.")
                        .scaledFont(15, weight: .medium, design: .rounded)
                        .foregroundStyle(Color.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 14) {
                        Text(String(format: String(localized: "%d × %d = ?"), challenge.left, challenge.right))
                            .scaledFont(34, weight: .heavy, design: .rounded, maxScale: 1.5)
                            .foregroundStyle(Color.terracottaDeep)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .accessibilityIdentifier("parentGateQuestion")

                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(spacing: 12) {
                                answerField
                                submitButton
                            }
                        } else {
                            HStack(spacing: 12) {
                                answerField
                                submitButton
                            }
                        }

                        if locked {
                            Text(
                                String(
                                    format: String(localized: "Too many attempts. Please wait %d seconds."),
                                    Int(lockRemaining.rounded(.up)))
                            )
                            .scaledFont(14, weight: .semibold, design: .rounded)
                            .foregroundStyle(Color.textAlert)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("parentGateLocked")
                        } else if showError {
                            Text("That was not the right answer.")
                                .scaledFont(14, weight: .semibold, design: .rounded)
                                .foregroundStyle(Color.textAlert)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("parentGateError")
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .card(radius: 26)

                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 26)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.never)
        }
        .onAppear {
            lockRemaining = model.parentGateRemainingLockout()
            if locked {
                answerFocused = false
            }
        }
        .onReceive(lockTimer) { _ in
            syncLock()
        }
        .task {
            // Focusing immediately in onAppear can be ignored while the
            // navigation push animation is still running (the caret appears
            // but the keyboard never comes up). Wait a moment instead.
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            if model.parentGateRemainingLockout() <= 0 {
                answerFocused = true
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    answerFocused = false
                }
                .accessibilityIdentifier("parentGateKeyboardDone")
            }
        }
    }

    private var answerField: some View {
        TextField("Answer", text: $input)
            .keyboardType(.numberPad)
            .multilineTextAlignment(.center)
            .scaledFont(28, weight: .heavy, design: .rounded, maxScale: 1.4)
            .foregroundStyle(Color.ink)
            .padding(.vertical, 12)
            .background(
                Color.terracotta.opacity(0.07),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .focused($answerFocused)
            .disabled(locked)
            .accessibilityIdentifier("parentGateField")
    }

    private var submitButton: some View {
        Button {
            submit()
        } label: {
            Text("Next")
                .scaledFont(20, weight: .heavy, design: .rounded, maxScale: 1.5)
                .foregroundStyle(Color.white)
                .padding(.horizontal, 22)
                .frame(
                    maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil,
                    minHeight: 60
                )
                .background(
                    LinearGradient(
                        colors: [
                            Color.terracotta.opacity(0.94),
                            Color.terracotta,
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
                .shadow(
                    color: Color.terracotta.opacity(0.35),
                    radius: 10,
                    x: 0,
                    y: 5
                )
        }
        .buttonStyle(.plain)
        .disabled(locked)
        .opacity(locked ? 0.45 : 1)
        .accessibilityIdentifier("parentGateSubmit")
    }

    /// Keeps the countdown in sync with the persisted guard and re-enables
    /// the field once the lockout has expired.
    private func syncLock() {
        let remaining = model.parentGateRemainingLockout()
        let wasLocked = lockRemaining > 0
        lockRemaining = remaining
        if remaining > 0 {
            answerFocused = false
        } else if wasLocked {
            input = ""
            showError = false
            answerFocused = true
        }
    }

    private func submit() {
        guard model.parentGateRemainingLockout() <= 0 else {
            lockRemaining = model.parentGateRemainingLockout()
            return
        }
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let value = Int(trimmed), challenge.isCorrect(value) {
            model.registerParentGateSuccess()
            answerFocused = false
            input = ""
            showError = false
            lockRemaining = 0
            onUnlock()
        } else {
            // Keep the same question during the lockout: regenerating it
            // would reward guessing with a fresh try.
            showError = true
            input = ""
            lockRemaining = model.registerParentGateFailure()
            answerFocused = lockRemaining <= 0
        }
    }
}
