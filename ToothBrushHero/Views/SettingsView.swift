import BrushCore
import SwiftUI

/// Parent settings, protected by `ParentGateView`.
struct SettingsView: View {
    @Environment(AppModel.self) private var model

    @State private var unlocked = false
    @State private var showResetConfirm = false
    @State private var showResetDone = false

    var body: some View {
        Group {
            if unlocked {
                settingsContent
            } else {
                ParentGateView {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        unlocked = true
                    }
                }
            }
        }
        .navigationTitle("Parents")
        // Re-check in the background (a voice may have been installed meanwhile).
        .task { await model.settings.refreshVoiceAvailability() }
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Storage warning (#13)

    private func storageWarningCard(_ warning: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .scaledFont(16, weight: .bold)
                .foregroundStyle(Color.terracottaLight)
            Text(warning)
                .scaledFont(14, weight: .semibold, design: .rounded)
                .foregroundStyle(Color.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("storageWarning")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 22)
    }

    // MARK: - Settings content

    private var settingsContent: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 16) {
                    if let warning = model.storageWarning {
                        storageWarningCard(warning)
                    }
                    durationCard
                    voiceCard
                    soundCard
                    musicCard
                    rebrushCard
                    puzzleCard
                    resetCard
                    tipsCard
                    privacyCard
                    versionFooter
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
        .confirmationDialog(
            "Really reset everything?",
            isPresented: $showResetConfirm,
            titleVisibility: .visible
        ) {
            Button("Reset everything", role: .destructive) {
                model.resetProgress()
                showResetDone = true
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Coins, trophies, brushing days and settings will be deleted.")
        }
        .alert("Reset", isPresented: $showResetDone) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Everything is like new again.")
        }
    }

    private var durationCard: some View {
        settingsCard(title: String(localized: "Brushing time"), icon: "timer") {
            Picker(
                String(localized: "Brushing time"),
                selection: Binding(
                    get: { model.settings.mode },
                    set: { model.settings.setMode($0) }
                )
            ) {
                ForEach(BrushMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("modePicker")

            Text(model.settings.mode.explanation)
                .scaledFont(13, weight: .medium, design: .rounded)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var voiceCard: some View {
        settingsCard(title: String(localized: "Spoken guidance"), icon: "speaker.wave.2.fill") {
            SettingsToggle(
                title: String(localized: "Voice guidance"),
                detail: String(localized: "Tells you which area to brush."),
                identifier: "voiceToggle",
                isOn: Binding(get: { model.settings.voiceEnabled }, set: { model.settings.setVoiceEnabled($0) })
            )
            if !model.settings.isVoiceAvailable {
                Text(Strings.voiceUnavailableHint)
                    .scaledFont(13, weight: .medium, design: .rounded)
                    .foregroundStyle(Color.textAlert)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("voiceUnavailableHint")
            }
        }
    }

    private var soundCard: some View {
        settingsCard(title: String(localized: "Tones"), icon: "bell.fill") {
            SettingsToggle(
                title: String(localized: "Transition sounds and fanfare"),
                detail: String(localized: "Short sounds when changing areas and at the end."),
                identifier: "soundToggle",
                isOn: Binding(get: { model.settings.soundEnabled }, set: { model.settings.setSoundEnabled($0) })
            )
        }
    }

    private var musicCard: some View {
        settingsCard(title: String(localized: "Music"), icon: "music.note") {
            SettingsToggle(
                title: String(localized: "Roman March"),
                detail: String(localized: "Plays in the background while brushing and sets the pace."),
                identifier: "musicToggle",
                isOn: Binding(get: { model.settings.musicEnabled }, set: { model.settings.setMusicEnabled($0) })
            )
        }
    }

    private var rebrushCard: some View {
        settingsCard(title: String(localized: "Re-brushing"), icon: "heart.fill") {
            Toggle(
                isOn: Binding(
                    get: { model.settings.rebrushReminder },
                    set: { model.settings.setRebrushReminder($0) }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Remind parents to re-brush")
                        .scaledFont(16, weight: .bold, design: .rounded)
                        .foregroundStyle(Color.ink)
                    Text("Shows a note for parents after each session.")
                        .scaledFont(13, weight: .medium, design: .rounded)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Color.terracotta)
            .accessibilityIdentifier("rebrushToggle")

            Button {
                model.settings.replayOnboarding()
            } label: {
                Text("Show the intro again")
                    .scaledFont(15, weight: .bold, design: .rounded)
                    .foregroundStyle(Color.terracottaDeep)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("replayOnboardingButton")
        }
    }

    private var puzzleCard: some View {
        settingsCard(title: String(localized: "Puzzle"), icon: "puzzlepiece") {
            Picker(
                String(localized: "Puzzle size"),
                selection: Binding(
                    get: { model.settings.puzzleGridSize },
                    set: { model.settings.setPuzzleGridSize($0) }
                )
            ) {
                ForEach(PuzzleState.allowedGridSizes, id: \.self) { size in
                    Text(String(format: String(localized: "%d × %d"), size, size)).tag(size)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("puzzleSizePicker")

            Text("Choose the size of the mosaic puzzle.")
                .scaledFont(13, weight: .medium, design: .rounded)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var resetCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.counterclockwise.circle.fill")
                    .scaledFont(16, weight: .bold)
                    .foregroundStyle(Color.terracottaLight)
                Text("Progress")
                    .scaledFont(18, weight: .heavy, design: .rounded)
                    .foregroundStyle(Color.ink)
            }
            Button {
                showResetConfirm = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "trash.fill")
                    Text("Reset progress")
                }
                .scaledFont(16, weight: .bold, design: .rounded)
                .foregroundStyle(Color.textAlert)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(
                    Color.terracottaLight.opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("resetButton")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 24)
    }

    private var tipsCard: some View {
        settingsCard(title: String(localized: "Tip for parents"), icon: "heart.fill") {
            Text(
                "Brush twice a day, including before bed. Brush together when you can and praise every round – even if it was not perfect. Milo is a motivation helper and does not replace a dental check-up."
            )
            .scaledFont(14, weight: .medium, design: .rounded)
            .foregroundStyle(Color.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Privacy (#23)

    private var privacyCard: some View {
        settingsCard(title: String(localized: "Privacy"), icon: "lock.shield.fill") {
            Text(
                "Everything stays on this device. No accounts, no advertising, no tracking services, no internet connection. Only progress, settings, the mosaic and Milo's wardrobe are stored. “Reset progress” deletes all data; deleting the app also removes everything."
            )
            .scaledFont(14, weight: .medium, design: .rounded)
            .foregroundStyle(Color.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("privacyCard")
        }
    }

    private var versionFooter: some View {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        return Text(String(format: String(localized: "Tooth Brush Hero %@"), version))
            .scaledFont(12, weight: .semibold, design: .rounded)
            .foregroundStyle(Color.textTertiary)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
    }

    // MARK: - Card helper

    private func settingsCard<Content: View>(
        title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .scaledFont(16, weight: .bold)
                    .foregroundStyle(Color.terracotta)
                Text(title)
                    .scaledFont(18, weight: .heavy, design: .rounded)
                    .foregroundStyle(Color.ink)
            }
            content()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 24)
    }
}

private struct SettingsToggle: View {
    let title: String
    let detail: String
    let identifier: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .typography(Typography.controlTitle)
                    .foregroundStyle(Color.ink)
                Text(detail)
                    .typography(Typography.detail)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(Color.terracotta)
        .accessibilityIdentifier(identifier)
    }
}

#Preview("Settings toggle") {
    SettingsToggle(
        title: "Voice guidance", detail: "Tells you which area to brush.", identifier: "voiceToggle",
        isOn: .constant(true)
    )
    .padding()
}

#if DEBUG
    #Preview("Settings") {
        NavigationStack { SettingsView().environment(AppModel(store: SettingsPreviewStore())) }
    }

    private final class SettingsPreviewStore: ProgressStore {
        private var progress = AppProgress()

        func load() throws -> AppProgress { progress }
        func save(_ progress: AppProgress) throws { self.progress = progress }
        func reset() { progress = AppProgress() }
    }
#endif
