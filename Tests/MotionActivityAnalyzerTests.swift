import XCTest
@testable import MetroSense

final class MotionActivityAnalyzerTests: XCTestCase {
    func test_summarize_countsSegmentsAndCommuteLikeTransitions() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let periods = [
            ActivityPeriod(startDate: start, confidenceRaw: "high", stationary: false, walking: true, running: false, automotive: false, cycling: false, unknown: false),
            ActivityPeriod(startDate: start.addingTimeInterval(600), confidenceRaw: "high", stationary: false, walking: false, running: false, automotive: true, cycling: false, unknown: false),
            ActivityPeriod(startDate: start.addingTimeInterval(2_400), confidenceRaw: "medium", stationary: false, walking: true, running: false, automotive: false, cycling: false, unknown: false),
            ActivityPeriod(startDate: start.addingTimeInterval(8_000), confidenceRaw: "low", stationary: true, walking: false, running: false, automotive: false, cycling: false, unknown: false)
        ]

        let summary = MotionActivityAnalyzer.summarize(periods)

        XCTAssertEqual(summary.totalPeriods, 4)
        XCTAssertEqual(summary.highConfidencePeriods, 2)
        XCTAssertEqual(summary.walkingSegments, 2)
        XCTAssertEqual(summary.automotiveSegments, 1)
        XCTAssertEqual(summary.commuteLikeTransitions, 1)
    }
}
