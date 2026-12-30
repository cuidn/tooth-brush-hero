import XCTest

@testable import BrushCore

final class MosaicMotifTests: XCTestCase {
    func testSixGatesUseEveryMotifOnceInStoryOrder() {
        XCTAssertEqual(MosaicMotif.sequence(forGateCount: 6), MosaicMotif.allCases)
    }

    func testFourGatesSpreadOverTheStoryAndEndWithTheColosseum() {
        XCTAssertEqual(
            MosaicMotif.sequence(forGateCount: 4),
            [.laurel, .eagle, .shield, .colosseum]
        )
    }

    func testSmallCountsAreDistinctAndEndWithTheFinale() {
        for count in 1...6 {
            let sequence = MosaicMotif.sequence(forGateCount: count)
            XCTAssertEqual(sequence.count, count)
            XCTAssertEqual(Set(sequence).count, count, "no motif repeats for \(count) gates")
            XCTAssertEqual(sequence.last, .colosseum)
        }
        XCTAssertEqual(MosaicMotif.sequence(forGateCount: 1), [.colosseum])
    }

    func testCountsBelowOneAreTreatedAsOne() {
        XCTAssertEqual(MosaicMotif.sequence(forGateCount: 0), [.colosseum])
        XCTAssertEqual(MosaicMotif.sequence(forGateCount: -3), [.colosseum])
    }

    func testMoreThanSixGatesCycle() {
        let sequence = MosaicMotif.sequence(forGateCount: 8)
        XCTAssertEqual(sequence.count, 8)
        XCTAssertEqual(Array(sequence[0..<6]), MosaicMotif.allCases)
        XCTAssertEqual(sequence[6], .laurel)
        XCTAssertEqual(sequence[7], .helmet)
    }

    func testUncoveredCountEdgesAndClamping() {
        XCTAssertEqual(MosaicReveal.uncoveredCount(progress: 0, cells: 16), 0)
        XCTAssertEqual(MosaicReveal.uncoveredCount(progress: 1, cells: 16), 16)
        XCTAssertEqual(MosaicReveal.uncoveredCount(progress: 0.5, cells: 16), 8)
        XCTAssertEqual(MosaicReveal.uncoveredCount(progress: 0.99, cells: 16), 15)
        XCTAssertEqual(MosaicReveal.uncoveredCount(progress: -1, cells: 16), 0)
        XCTAssertEqual(MosaicReveal.uncoveredCount(progress: 7, cells: 16), 16)
        XCTAssertEqual(MosaicReveal.uncoveredCount(progress: .nan, cells: 16), 0)
        XCTAssertEqual(MosaicReveal.uncoveredCount(progress: .infinity, cells: 16), 16)
        XCTAssertEqual(MosaicReveal.uncoveredCount(progress: -.infinity, cells: 16), 0)
        XCTAssertEqual(MosaicReveal.uncoveredCount(progress: 0.5, cells: 0), 0)
        XCTAssertEqual(MosaicReveal.uncoveredCount(progress: 0.5, cells: -4), 0)
    }

    func testUncoveredCountIsMonotonic() {
        var previous = 0
        for step in 0...100 {
            let count = MosaicReveal.uncoveredCount(progress: Double(step) / 100, cells: 25)
            XCTAssertGreaterThanOrEqual(count, previous)
            previous = count
        }
        XCTAssertEqual(previous, 25)
    }

    func testOrderIsADeterministicPermutation() {
        let first = MosaicReveal.order(cells: 36, seed: 7)
        XCTAssertEqual(first.sorted(), Array(0..<36))
        XCTAssertEqual(first, MosaicReveal.order(cells: 36, seed: 7))
        XCTAssertNotEqual(first, MosaicReveal.order(cells: 36, seed: 8))
        XCTAssertNotEqual(first, Array(0..<36), "the order must actually scatter")
    }

    func testOrderHandlesDegenerateSizes() {
        XCTAssertEqual(MosaicReveal.order(cells: 0, seed: 1), [])
        XCTAssertEqual(MosaicReveal.order(cells: -2, seed: 1), [])
        XCTAssertEqual(MosaicReveal.order(cells: 1, seed: 1), [0])
    }
}
