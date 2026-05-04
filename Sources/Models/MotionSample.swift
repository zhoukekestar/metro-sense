import Foundation
import SwiftData

/// Raw sensor sample captured during a trip.
/// Used both for offline pattern extraction (Phase 2) and as training data
/// for the activity classifier (Phase 3).
///
/// Note: high-frequency motion data adds up fast. Phase 1 should aggressively
/// prune samples older than the learning window once patterns are extracted.
@Model
final class MotionSample {
    var timestamp: Date

    // CMDeviceMotion — user acceleration, gravity stripped out.
    var accX: Double
    var accY: Double
    var accZ: Double

    // CMDeviceMotion — rotation rate (gyro).
    var rotationX: Double
    var rotationY: Double
    var rotationZ: Double

    /// Relative altitude from CMAltimeter, in meters. Optional — not all
    /// devices have a barometer.
    var altitude: Double?
    /// Atmospheric pressure in kPa from CMAltimeter.
    var pressure: Double?

    /// Foreign key into `TripRecord.id`. Nil while collecting raw learning data
    /// outside any identified trip.
    var tripID: UUID?

    init(
        timestamp: Date,
        accX: Double,
        accY: Double,
        accZ: Double,
        rotationX: Double = 0,
        rotationY: Double = 0,
        rotationZ: Double = 0,
        altitude: Double? = nil,
        pressure: Double? = nil,
        tripID: UUID? = nil
    ) {
        self.timestamp = timestamp
        self.accX = accX
        self.accY = accY
        self.accZ = accZ
        self.rotationX = rotationX
        self.rotationY = rotationY
        self.rotationZ = rotationZ
        self.altitude = altitude
        self.pressure = pressure
        self.tripID = tripID
    }
}
