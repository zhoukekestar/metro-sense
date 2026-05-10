import XCTest
@testable import MetroSense

@MainActor
final class MockDataAndLearningTests: XCTestCase {
    func test_seedSevenDays_drivesPatternExtractionAndLearningProgress() throws {
        let container = AppModelContainer.make(inMemory: true)
        let context = container.mainContext
        let suiteName = "metrosense.learning.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let appState = AppState(storage: defaults)
        appState.markOnboardingComplete()

        let result = try MockSensorDataSeeder.seedSevenDays(context: context, store: SensorSampleStore(context: context, journal: NullSensorJournal()))
        XCTAssertEqual(result.days, 7)
        XCTAssertEqual(result.visits, 14)
        XCTAssertGreaterThan(result.motionSamples, 3_000)
        XCTAssertGreaterThan(result.locationSamples, 300)
        XCTAssertGreaterThan(result.activities, 40)

        let extracted = try XCTUnwrap(PatternExtractor.extract(from: context))
        XCTAssertGreaterThanOrEqual(extracted.segments.count, 10)

        let snapshot = try LearningProgressEvaluator.evaluate(context: context, appState: appState)
        XCTAssertGreaterThanOrEqual(snapshot.validCommuteSamples, 7)
        XCTAssertEqual(appState.phase, .calibrating)
    }

    func test_captureCoordinatorSeedsMockDataAndRefreshesProgress() throws {
        let container = AppModelContainer.make(inMemory: true)
        let context = container.mainContext
        let suiteName = "metrosense.coordinator.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let appState = AppState(storage: defaults)
        appState.markOnboardingComplete()
        let coordinator = SensorCaptureCoordinator(modelContext: context, journal: NullSensorJournal())

        let result = try coordinator.seedMockData(days: 2)
        coordinator.refreshLearningProgress(appState: appState)
        coordinator.flush()
        coordinator.sync(with: .onboarding)
        coordinator.captureState = .learning
        coordinator.stop()

        XCTAssertEqual(result.days, 2)
        XCTAssertGreaterThan(result.motionSamples, 500)
        XCTAssertNil(coordinator.lastErrorMessage)
        XCTAssertGreaterThanOrEqual(appState.validCommuteSamples, 2)
        XCTAssertEqual(coordinator.storageSummary().totalBytes, 0)
        XCTAssertEqual(coordinator.captureState, .stopped)
    }
}
