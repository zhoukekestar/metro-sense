import Foundation
import SwiftData

enum LocationSampleSource: String, Codable, CaseIterable {
    case standard
    case significantChange
}

/// Raw CoreLocation point captured during Phase 1 learning.
@Model
final class LocationSample {
    var timestamp: Date
    var latitude: Double
    var longitude: Double
    var horizontalAccuracy: Double
    var verticalAccuracy: Double
    var altitude: Double
    var speed: Double
    var course: Double
    var sourceRaw: String
    var tripID: UUID?

    var source: LocationSampleSource {
        get { LocationSampleSource(rawValue: sourceRaw) ?? .standard }
        set { sourceRaw = newValue.rawValue }
    }

    init(
        timestamp: Date,
        latitude: Double,
        longitude: Double,
        horizontalAccuracy: Double,
        verticalAccuracy: Double,
        altitude: Double,
        speed: Double,
        course: Double,
        source: LocationSampleSource,
        tripID: UUID? = nil
    ) {
        self.timestamp = timestamp
        self.latitude = latitude
        self.longitude = longitude
        self.horizontalAccuracy = horizontalAccuracy
        self.verticalAccuracy = verticalAccuracy
        self.altitude = altitude
        self.speed = speed
        self.course = course
        self.sourceRaw = source.rawValue
        self.tripID = tripID
    }
}
