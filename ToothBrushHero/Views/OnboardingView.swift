import BrushCore
import SwiftUI

/// Three-page first-run introduction (#6): the story, how brushing works
/// (areas and surfaces) and a page for parents. Shown once, skippable, and
/// replayable from the parent settings. Page changes are cross-fades; with
/// Reduce Motion they switch instantly.
struct OnboardingView: View {
    @Environment(\.appReduceMotion) private var reduceMotion
    let onFinish: () -> Void

    @State private var page = 0

    private struct Page {
        let symbol: String
        let title: String
        let message: String
    }

    private var pages: [Page] {
        [
            Page(
                symbol: "shield.lefthalf.filled",
                title: String(localized: "Ave, hero!"),
                message: String(
                    localized:
                        "Milo the tooth guards the gates against the germ barbarians. Brush every area to liberate all gates – and earn coins and trophies."
                )
            ),
            Page(
                symbol: "mouth.fill",
                title: String(localized: "Every area in three steps"),
                message: String(
                    localized:
                        "Each area takes 30 seconds: first the outside, then the inside, then the chewing surfaces. Milo tells you when to switch."
                )
            ),
            Page(
                symbol: "heart.fill",
                title: String(localized: "For parents"),
                message: String(
                    localized:
                        "Children still need help: take a look and re-brush afterwards. The parent area (behind a short maths question) has settings, a re-brush reminder and tips."
                )
            ),
        ]
    }

    private var isLastPage: Bool { page == pages.count - 1 }

    var body: some View {
        let current = pages[page]
        ZStack {
            LinearGradient(
                colors: [Color.imperialPurple, Color.terracotta],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 18) {
                HStack {
                    Spacer()
                    if !isLastPage {
                        Button(action: onFinish) {
                            Text("Skip")
                                .scaledFont(16, weight: .bold, design: .rounded)
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("onboardingSkip")
                    }
                }

                Spacer(minLength: 0)

                VStack(spacing: 18) {
                    ToothMascot(mood: page == 0 ? .celebrating : .happy, size: 150, outfit: MiloOutfit())
                        .accessibilityHidden(true)
                    Image(systemName: current.symbol)
                        .scaledFont(30, weight: .bold)
                        .foregroundStyle(Color.goldLight)
                        .accessibilityHidden(true)
                    Text(current.title)
                        .scaledFont(30, weight: .heavy, design: .rounded, maxScale: 1.4)
                        .foregroundStyle(Color.white)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("onboardingTitle")
                    Text(current.message)
                        .scaledFont(18, weight: .semibold, design: .rounded, maxScale: 1.4)
                        .foregroundStyle(Color.white.opacity(0.95))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("onboardingMessage")
                }
                .id(page)
                .transition(reduceMotion ? .identity : .opacity)

                Spacer(minLength: 0)

                pageDots

                Button(action: advance) {
                    Text(isLastPage ? "Let's go!" : "Next")
                        .scaledFont(22, weight: .heavy, design: .rounded)
                }
                .buttonStyle(PrimaryButtonStyle(color: Color.laurel))
                .accessibilityIdentifier(isLastPage ? "onboardingStart" : "onboardingNext")
            }
            .padding(.horizontal, 26)
            .padding(.bottom, 22)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("onboarding")
    }

    private var pageDots: some View {
        HStack(spacing: 8) {
            ForEach(0..<pages.count, id: \.self) { index in
                Circle()
                    .fill(index == page ? Color.white : Color.white.opacity(0.4))
                    .frame(width: 9, height: 9)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            String(format: String(localized: "Page %d of %d"), page + 1, pages.count)
        )
    }

    private func advance() {
        if isLastPage {
            onFinish()
        } else if reduceMotion {
            page += 1
        } else {
            withAnimation(.easeInOut(duration: 0.25)) { page += 1 }
        }
    }
}
