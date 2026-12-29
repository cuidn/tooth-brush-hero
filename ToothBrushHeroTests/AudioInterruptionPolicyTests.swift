import XCTest

@testable import ToothBrushHero

/// Pure interruption state machine (#15).
@MainActor
final class AudioInterruptionPolicyTests: XCTestCase {

    func testInterruptionBeganWhilePlayingPausesAndResumesAfterEnd() {
        var policy = AudioInterruptionPolicy()
        XCTAssertEqual(policy.began(musicIsPlaying: true), .pauseMusic)
        XCTAssertEqual(
            policy.ended(shouldResume: true, musicEnabled: true),
            .activateSessionAndResumeMusic
        )
    }

    func testInterruptionBeganWhileSilentDoesNotResume() {
        var policy = AudioInterruptionPolicy()
        XCTAssertNil(policy.began(musicIsPlaying: false))
        XCTAssertNil(policy.ended(shouldResume: true, musicEnabled: true))
    }

    func testInterruptionEndWithoutShouldResumeDoesNothing() {
        var policy = AudioInterruptionPolicy()
        XCTAssertEqual(policy.began(musicIsPlaying: true), .pauseMusic)
        XCTAssertNil(policy.ended(shouldResume: false, musicEnabled: true))
    }

    func testInterruptionEndWhileMusicDisabledDoesNotResume() {
        var policy = AudioInterruptionPolicy()
        XCTAssertEqual(policy.began(musicIsPlaying: true), .pauseMusic)
        XCTAssertNil(policy.ended(shouldResume: true, musicEnabled: false))
    }

    func testWasPlayingIsResetAfterTheInterruptionEnds() {
        var policy = AudioInterruptionPolicy()
        XCTAssertEqual(policy.began(musicIsPlaying: true), .pauseMusic)
        XCTAssertEqual(
            policy.ended(shouldResume: true, musicEnabled: true),
            .activateSessionAndResumeMusic
        )
        XCTAssertFalse(policy.wasPlaying)

        // A second interruption that began while silent must not resume.
        XCTAssertNil(policy.began(musicIsPlaying: false))
        XCTAssertNil(policy.ended(shouldResume: true, musicEnabled: true))
    }
}
