import XCTest

@testable import ToothBrushHero

/// Reduce Motion resolution and the progress-ring schedule (#20).
@MainActor
final class MotionPolicyTests: XCTestCase {
    func testSystemReduceMotionAlwaysApplies() {
        XCTAssertTrue(MotionPolicy.shouldReduceMotion(system: true, forced: false))
        XCTAssertTrue(MotionPolicy.shouldReduceMotion(system: true, forced: true))
    }

    func testFastModeForcesReduceMotionEvenWhenSystemAllowsMotion() {
        XCTAssertTrue(MotionPolicy.shouldReduceMotion(system: false, forced: true))
    }

    func testMotionIsKeptWhenNeitherAsksToReduceIt() {
        XCTAssertFalse(MotionPolicy.shouldReduceMotion(system: false, forced: false))
    }

    func testRingTimelineRunsOnlyWhileBrushingWithMotionAllowed() {
        XCTAssertFalse(LiveProgressRing.isTimelinePaused(isPaused: false, reduceMotion: false))
        XCTAssertTrue(LiveProgressRing.isTimelinePaused(isPaused: true, reduceMotion: false))
    }

    func testRingTimelineIsPausedWithReduceMotion() {
        XCTAssertTrue(LiveProgressRing.isTimelinePaused(isPaused: false, reduceMotion: true))
        XCTAssertTrue(LiveProgressRing.isTimelinePaused(isPaused: true, reduceMotion: true))
    }
}
