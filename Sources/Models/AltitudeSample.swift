import Foundation
import SwiftData

/// Raw CMAltimeter reading captured independently from motion samples.
@Model
final class AltitudeSample {
    var timestamp: Date
    var relativeAltitude: Double
    var pressure: Double
    var tripID: UUID?

    init(
        timestamp: Date,
        relativeAltitude: Double,
        pressure: Double,
        tripID: UUID? = nil
    ) {
        self.timestamp = timestamp
        self.relativeAltitude = relativeAltitude
        self.pressure = pressure
        self.tripID = tripID
    }
}
