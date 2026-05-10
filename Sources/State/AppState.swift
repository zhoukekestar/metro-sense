import Foundation
import Observation

/// Three-state lifecycle described in plan.md §3.
/// `onboarding` is a pre-phase before the user has granted permissions.
@Observable
final class AppState {
    enum Phase: String, Codable, CaseIterable {
        case onboarding
        case learning
        case calibrating
        case working
    }

    var phase: Phase
    var firstLaunchDate: Date?
    var validCommuteSamples: Int
    var consecutiveCorrectPredictions: Int
    var consecutiveFailedPredictions: Int

    private let storage: UserDefaults

    /// Number of valid commute samples required to leave the learning phase
    /// (plan.md §4.2 step 6).
    static let learningSampleTarget = 3
    /// Consecutive correct predictions required to leave calibrating (plan.md §3.2).
    static let calibrationCorrectTarget = 3
    /// Consecutive failed predictions that drop us back to calibrating from working
    /// (plan.md §3.3 fallback rule).
    static let workingFailureThreshold = 3

    init(storage: UserDefaults = .standard) {
        self.storage = storage
        let raw = storage.string(forKey: Keys.phase) ?? Phase.onboarding.rawValue
        self.phase = Phase(rawValue: raw) ?? .onboarding
        self.firstLaunchDate = storage.object(forKey: Keys.firstLaunch) as? Date
        self.validCommuteSamples = storage.integer(forKey: Keys.samples)
        self.consecutiveCorrectPredictions = storage.integer(forKey: Keys.correct)
        self.consecutiveFailedPredictions = storage.integer(forKey: Keys.failed)
    }

    var learningProgress: Double {
        let target = Double(Self.learningSampleTarget)
        return min(Double(validCommuteSamples) / target, 1.0)
    }

    func transition(to newPhase: Phase) {
        guard newPhase != phase else { return }
        AppLogger.shared.log(
            "State transition: \(phase.rawValue) → \(newPhase.rawValue)",
            category: .state
        )
        phase = newPhase
        storage.set(newPhase.rawValue, forKey: Keys.phase)
    }

    func markOnboardingComplete() {
        if firstLaunchDate == nil {
            let now = Date()
            firstLaunchDate = now
            storage.set(now, forKey: Keys.firstLaunch)
        }
        if phase == .onboarding {
            transition(to: .learning)
        }
    }

    func recordCommuteSample() {
        validCommuteSamples += 1
        storage.set(validCommuteSamples, forKey: Keys.samples)
        evaluateTransition()
    }

    func updateValidCommuteSamples(_ count: Int) {
        let clamped = max(count, 0)
        guard clamped != validCommuteSamples else { return }
        validCommuteSamples = clamped
        storage.set(validCommuteSamples, forKey: Keys.samples)
        evaluateTransition()
    }

    func setValidCommuteSamples(_ count: Int) {
        updateValidCommuteSamples(count)
    }

    func recordPrediction(correct: Bool) {
        if correct {
            consecutiveCorrectPredictions += 1
            consecutiveFailedPredictions = 0
        } else {
            consecutiveFailedPredictions += 1
            consecutiveCorrectPredictions = 0
        }
        storage.set(consecutiveCorrectPredictions, forKey: Keys.correct)
        storage.set(consecutiveFailedPredictions, forKey: Keys.failed)
        evaluateTransition()
    }

    /// Pattern drift trigger from plan.md §3.3 — call this when the inference
    /// engine detects a new mode (different start station, off-schedule departure, etc.).
    /// Resets both prediction counters so the user gets a clean re-calibration.
    func handlePatternDrift() {
        AppLogger.shared.log("Pattern drift detected — falling back to calibrating", category: .state)
        consecutiveCorrectPredictions = 0
        consecutiveFailedPredictions = 0
        storage.set(0, forKey: Keys.correct)
        storage.set(0, forKey: Keys.failed)
        if phase == .working {
            transition(to: .calibrating)
        }
    }

    private func evaluateTransition() {
        switch phase {
        case .onboarding:
            break
        case .learning:
            if validCommuteSamples >= Self.learningSampleTarget {
                transition(to: .calibrating)
            }
        case .calibrating:
            if consecutiveCorrectPredictions >= Self.calibrationCorrectTarget {
                transition(to: .working)
            }
        case .working:
            if consecutiveFailedPredictions >= Self.workingFailureThreshold {
                transition(to: .calibrating)
            }
        }
    }

    private enum Keys {
        static let phase = "metrosense.appPhase"
        static let firstLaunch = "metrosense.firstLaunchDate"
        static let samples = "metrosense.validCommuteSamples"
        static let correct = "metrosense.consecutiveCorrect"
        static let failed = "metrosense.consecutiveFailed"
    }
}

extension AppState {
    /// Build an in-memory state for SwiftUI previews / tests.
    static func preview(phase: Phase) -> AppState {
        let suite = UserDefaults(suiteName: "metrosense.preview.\(UUID().uuidString)")!
        let state = AppState(storage: suite)
        state.transition(to: phase)
        return state
    }
}
