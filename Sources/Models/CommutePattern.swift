import Foundation
import SwiftData

/// One learned commute mode (e.g. "morning home → work").
/// A user may have multiple patterns over time (plan.md §7 — multi-route support).
@Model
final class CommutePattern {
    var id: UUID
    var directionRaw: String

    /// Stable ID into `StationModel` of the typical boarding station.
    var startStationID: String?
    /// Stable ID into `StationModel` of the typical alighting station.
    var endStationID: String?

    /// Typical departure time, encoded as minutes since midnight (0–1439).
    /// Stored as Int for cheap comparisons / clustering.
    var typicalDepartureMinutes: Int
    /// Typical number of stations traversed start → end.
    var typicalStationCount: Int
    /// Confidence in [0, 1]. Drives transition from learning → calibrating
    /// (plan.md §4.2 step 6).
    var confidence: Double

    var createdAt: Date
    var updatedAt: Date

    var direction: CommuteDirection {
        get { CommuteDirection(rawValue: directionRaw) ?? .morning }
        set { directionRaw = newValue.rawValue }
    }

    init(
        direction: CommuteDirection,
        startStationID: String? = nil,
        endStationID: String? = nil,
        typicalDepartureMinutes: Int = 0,
        typicalStationCount: Int = 0,
        confidence: Double = 0
    ) {
        self.id = UUID()
        self.directionRaw = direction.rawValue
        self.startStationID = startStationID
        self.endStationID = endStationID
        self.typicalDepartureMinutes = typicalDepartureMinutes
        self.typicalStationCount = typicalStationCount
        self.confidence = confidence
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}
