import XCTest

@testable import BrushCore

final class ParentGateTests: XCTestCase {

    // G1
    func testGeneratedChallengesStayInRange() {
        var generator = SeededGenerator(seed: 42)
        for _ in 0..<500 {
            let challenge = ParentGate.randomChallenge(using: &generator)
            XCTAssertTrue((11...19).contains(challenge.left), "left out of range: \(challenge.left)")
            XCTAssertTrue((3...9).contains(challenge.right), "right out of range: \(challenge.right)")
            XCTAssertEqual(challenge.answer, challenge.left * challenge.right)
        }
    }

    // G2
    func testAnswerCheck() {
        let challenge = ParentGateChallenge(left: 14, right: 7)
        XCTAssertEqual(challenge.answer, 98)
        XCTAssertTrue(challenge.isCorrect(98))
        XCTAssertFalse(challenge.isCorrect(97))
        XCTAssertFalse(challenge.isCorrect(0))
        XCTAssertFalse(challenge.isCorrect(-98))
    }

    // G3
    func testSeededGenerationIsReproducible() {
        var generatorA = SeededGenerator(seed: 1234)
        var generatorB = SeededGenerator(seed: 1234)
        for _ in 0..<20 {
            let a = ParentGate.randomChallenge(using: &generatorA)
            let b = ParentGate.randomChallenge(using: &generatorB)
            XCTAssertEqual(a, b)
        }
    }

    func testChallengesVary() {
        var generator = SeededGenerator(seed: 7)
        let challenges = (0..<50).map { _ in ParentGate.randomChallenge(using: &generator) }
        let distinct = Set(challenges.map { "\($0.left)x\($0.right)" })
        XCTAssertGreaterThan(distinct.count, 10)
    }
}
