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

    private let store: SensorSampleStore
    private let locationCollector: LocationDataCollector
    private let motionCollector: MotionDataCollector

    init(modelContext: ModelContext) {
        let store = SensorSampleStore(context: modelContext)
        self.store = store
        self.locationCollector = LocationDataCollector(store: store)
        self.motionCollector = MotionDataCollector(store: store)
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
    }

    func stop() {
        guard captureState != .stopped else { return }
        captureState = .stopped
        locationCollector.stopLearningCapture()
        motionCollector.stopLearningCapture()
        store.flush()
        AppLogger.shared.log("Sensor capture coordinator stopped", category: .sensor)
    }
}

extension SensorCaptureCoordinator {
    static func preview() -> SensorCaptureCoordinator {
        SensorCaptureCoordinator(modelContext: AppModelContainer.make(inMemory: true).mainContext)
    }
}
