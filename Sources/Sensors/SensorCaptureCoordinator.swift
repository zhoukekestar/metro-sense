import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class SensorCaptureCoordinator {
    enum CaptureState: String {
        case stopped
        case learning
    }

    var captureState: CaptureState = .stopped
    var lastErrorMessage: String?

    private let modelContext: ModelContext
    private let store: SensorSampleStore
    private let locationCollector: LocationDataCollector
    private let motionCollector: MotionDataCollector
    private let activityImporter: HistoricalActivityImporter

    init(modelContext: ModelContext, journal: SensorJournalRecording = DailySensorJournal()) {
        self.modelContext = modelContext
        let store = SensorSampleStore(context: modelContext, journal: journal)
        self.store = store
        self.locationCollector = LocationDataCollector(store: store)
        self.motionCollector = MotionDataCollector(store: store)
        self.activityImporter = HistoricalActivityImporter(store: store)
    }

    func sync(with phase: AppState.Phase) {
        switch phase {
        case .onboarding:
            stop()
        case .learning, .calibrating, .working:
            startLearningCapture()
        }
    }

    func startLearningCapture() {
        guard captureState == .stopped else { return }
        captureState = .learning
        AppLogger.shared.log("Sensor capture coordinator started", category: .sensor)
        locationCollector.startLearningCapture()
        motionCollector.startLearningCapture()
        Task {
            let result = await importRecentSystemActivity(days: 7)
            AppLogger.shared.log(result.message, category: .sensor)
        }
    }

    func stop() {
        guard captureState != .stopped else { return }
        captureState = .stopped
        locationCollector.stopLearningCapture()
        motionCollector.stopLearningCapture()
        store.flush()
        AppLogger.shared.log("Sensor capture coordinator stopped", category: .sensor)
    }

    func storageSummary() -> SensorJournalStorageSummary {
        store.storageSummary()
    }

    func importRecentSystemActivity(days: Int = 7) async -> HistoricalActivityImportResult {
        await activityImporter.importRecentActivity(days: days)
    }

    func flush() {
        store.flush()
    }

    func seedMockData(days: Int = 7) throws -> MockSensorDataSeeder.Result {
        let result = try MockSensorDataSeeder.seed(days: days, context: modelContext, store: store)
        store.flush()
        return result
    }

    func refreshLearningProgress(appState: AppState) {
        do {
            _ = try LearningProgressEvaluator.evaluate(context: modelContext, appState: appState)
        } catch {
            lastErrorMessage = error.localizedDescription
            AppLogger.shared.log("Learning progress refresh failed: \(error)", category: .inference, level: .error)
        }
    }
}

extension SensorCaptureCoordinator {
    static func preview() -> SensorCaptureCoordinator {
        SensorCaptureCoordinator(modelContext: AppModelContainer.make(inMemory: true).mainContext)
    }
}
