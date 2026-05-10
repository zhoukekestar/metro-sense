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

    func test_modelComputedPropertiesRoundTripAndFallback() {
        let station = StationModel(
            id: "sh-1-xujiahui",
            name: "徐家汇",
            line: "1",
            latitude: 31.194,
            longitude: 121.437,
            city: "Shanghai"
        )
        XCTAssertEqual(station.id, "sh-1-xujiahui")
        XCTAssertEqual(station.city, "Shanghai")

        let trip = TripRecord(direction: .morning, startTime: Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(trip.direction, .morning)
        trip.direction = .evening
        trip.feedback = .missed
        XCTAssertEqual(trip.directionRaw, "evening")
        XCTAssertEqual(trip.feedbackRaw, "missed")
        trip.directionRaw = "unexpected"
        trip.feedbackRaw = "unexpected"
        XCTAssertEqual(trip.direction, .morning)
        XCTAssertNil(trip.feedback)

        let pattern = CommutePattern(
            direction: .morning,
            startStationID: "home",
            endStationID: "work",
            typicalDepartureMinutes: 480,
            typicalStationCount: 8,
            confidence: 0.7
        )
        pattern.direction = .evening
        XCTAssertEqual(pattern.directionRaw, "evening")
        pattern.directionRaw = "unexpected"
        XCTAssertEqual(pattern.direction, .morning)

        let location = LocationSample(
            timestamp: Date(timeIntervalSince1970: 1_700_000_100),
            latitude: 31,
            longitude: 121,
            horizontalAccuracy: 12,
            verticalAccuracy: 20,
            altitude: 5,
            speed: 1,
            course: 90,
            source: .standard
        )
        location.source = .significantChange
        XCTAssertEqual(location.sourceRaw, "significantChange")
        location.sourceRaw = "unexpected"
        XCTAssertEqual(location.source, .standard)
    }

    func test_appLoggerExposesCurrentAndRotatedLogURLs() {
        AppLogger.shared.log("unit-test-log-url", category: .sensor)
        Thread.sleep(forTimeInterval: 0.05)
        XCTAssertEqual(AppLogger.shared.currentLogURL.pathExtension, "log")
        XCTAssertTrue(AppLogger.shared.allLogURLs.allSatisfy { $0.pathExtension == "log" })
    }
}
