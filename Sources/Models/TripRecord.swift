import Foundation
import SwiftData

/// One end-to-end commute. Created when the inference engine detects subway
/// entry, finalized when GPS recovers + walking pattern resumes (plan.md §4.3).
@Model
final class TripRecord {
    var id: UUID
    var startTime: Date
    var endTime: Date?

    var startStationID: String?
    var endStationID: String?
    /// What the engine *predicted* the destination would be — recorded so we
    /// can grade ourselves against `endStationID` (the actual disembark).
    var predictedEndStationID: String?

    var stationCount: Int
    var directionRaw: String

    /// User's verdict on the trip. nil = no feedback yet.
    var feedbackRaw: String?

    var notes: String?

    var direction: CommuteDirection {
        get { CommuteDirection(rawValue: directionRaw) ?? .morning }
        set { directionRaw = newValue.rawValue }
    }

    var feedback: Feedback? {
        get { feedbackRaw.flatMap(Feedback.init(rawValue:)) }
        set { feedbackRaw = newValue?.rawValue }
    }

    enum Feedback: String, Codable {
        case correct
        case wrong
        case missed   // user said "you forgot to remind me"
    }

    init(direction: CommuteDirection, startTime: Date = Date()) {
        self.id = UUID()
        self.startTime = startTime
        self.directionRaw = direction.rawValue
        self.stationCount = 0
    }
}
