import BrushCore
import SwiftUI

/// Parent settings, protected by `ParentGateView`.
struct SettingsView: View {
    @EnvironmentObject private var model: AppModel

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
        .task { await model.refreshVoiceAvailability() }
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
                    set: { model.setMode($0) }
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
            Toggle(
                isOn: Binding(
                    get: { model.settings.voiceEnabled },
                    set: { model.setVoiceEnabled($0) }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Voice guidance")
                        .scaledFont(16, weight: .bold, design: .rounded)
                        .foregroundStyle(Color.ink)
                    Text("Tells you which area to brush.")
                        .scaledFont(13, weight: .medium, design: .rounded)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Color.terracotta)
            .accessibilityIdentifier("voiceToggle")

            if !model.isVoiceAvailable {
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
            Toggle(
                isOn: Binding(
                    get: { model.settings.soundEnabled },
                    set: { model.setSoundEnabled($0) }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Transition sounds and fanfare")
                        .scaledFont(16, weight: .bold, design: .rounded)
                        .foregroundStyle(Color.ink)
                    Text("Short sounds when changing areas and at the end.")
                        .scaledFont(13, weight: .medium, design: .rounded)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Color.terracotta)
            .accessibilityIdentifier("soundToggle")
        }
    }

    private var musicCard: some View {
        settingsCard(title: String(localized: "Music"), icon: "music.note") {
            Toggle(
                isOn: Binding(
                    get: { model.settings.musicEnabled },
                    set: { model.setMusicEnabled($0) }
                )
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Roman March")
                        .scaledFont(16, weight: .bold, design: .rounded)
                        .foregroundStyle(Color.ink)
                    Text("Plays in the background while brushing and sets the pace.")
                        .scaledFont(13, weight: .medium, design: .rounded)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(Color.terracotta)
            .accessibilityIdentifier("musicToggle")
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
                "Brushing twice a day for two minutes is better than once for three minutes. Brush together when you can and praise every round – even if it was not perfect. Milo is a motivation helper and does not replace a dental check-up."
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
