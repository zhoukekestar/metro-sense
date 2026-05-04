import XCTest
@testable import MetroSense

final class AppStateTests: XCTestCase {
    private var state: AppState!
    private var suite: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "metrosense.tests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)!
        state = AppState(storage: suite)
    }

    override func tearDown() {
        suite.removePersistentDomain(forName: suiteName)
        state = nil
        suite = nil
        suiteName = nil
        super.tearDown()
    }

    func test_freshState_startsInOnboarding() {
        XCTAssertEqual(state.phase, .onboarding)
    }

    func test_markOnboardingComplete_transitionsToLearning() {
        state.markOnboardingComplete()
        XCTAssertEqual(state.phase, .learning)
        XCTAssertNotNil(state.firstLaunchDate)
    }

    func test_threeSamples_promotesLearningToCalibrating() {
        state.markOnboardingComplete()
        state.recordCommuteSample()
        state.recordCommuteSample()
        XCTAssertEqual(state.phase, .learning, "Should still be learning at 2 samples")
        state.recordCommuteSample()
        XCTAssertEqual(state.phase, .calibrating)
    }

    func test_threeCorrectPredictions_promotesCalibratingToWorking() {
        state.transition(to: .calibrating)
        state.recordPrediction(correct: true)
        state.recordPrediction(correct: true)
        XCTAssertEqual(state.phase, .calibrating)
        state.recordPrediction(correct: true)
        XCTAssertEqual(state.phase, .working)
    }

    func test_failedPredictionResetsConsecutiveCorrect() {
        state.transition(to: .calibrating)
        state.recordPrediction(correct: true)
        state.recordPrediction(correct: true)
        state.recordPrediction(correct: false)
        // Now need 3 fresh wins, not just one more.
        state.recordPrediction(correct: true)
        state.recordPrediction(correct: true)
        XCTAssertEqual(state.phase, .calibrating)
        state.recordPrediction(correct: true)
        XCTAssertEqual(state.phase, .working)
    }

    func test_threeFailuresInWorking_fallsBackToCalibrating() {
        state.transition(to: .working)
        state.recordPrediction(correct: false)
        state.recordPrediction(correct: false)
        XCTAssertEqual(state.phase, .working)
        state.recordPrediction(correct: false)
        XCTAssertEqual(state.phase, .calibrating)
    }

    func test_patternDriftFromWorking_returnsToCalibrating() {
        state.transition(to: .working)
        state.handlePatternDrift()
        XCTAssertEqual(state.phase, .calibrating)
        XCTAssertEqual(state.consecutiveCorrectPredictions, 0)
    }

    func test_patternDriftWhileLearning_isNoOp() {
        state.markOnboardingComplete()
        state.handlePatternDrift()
        XCTAssertEqual(state.phase, .learning)
    }

    func test_phasePersistsAcrossInstances() {
        state.markOnboardingComplete()
        state.recordCommuteSample()
        state.recordCommuteSample()
        state.recordCommuteSample()
        XCTAssertEqual(state.phase, .calibrating)

        // New instance reading the same UserDefaults suite should land in calibrating.
        let reloaded = AppState(storage: suite)
        XCTAssertEqual(reloaded.phase, .calibrating)
        XCTAssertEqual(reloaded.validCommuteSamples, 3)
    }

    func test_learningProgressClampedAtOne() {
        state.markOnboardingComplete()
        for _ in 0..<10 { state.recordCommuteSample() }
        XCTAssertLessThanOrEqual(state.learningProgress, 1.0)
    }
}
