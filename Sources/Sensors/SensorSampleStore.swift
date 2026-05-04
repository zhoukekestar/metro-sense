import Foundation
import CoreLocation
import CoreMotion
import SwiftData

@MainActor
final class SensorSampleStore {
    private let context: ModelContext
    private var pendingInsertCount = 0
    private var latestAltitude: Double?
    private var latestPressure: Double?

    static let autosaveBatchSize = 50

    init(context: ModelContext) {
        self.context = context
    }

    func recordLocation(_ location: CLLocation, source: LocationSampleSource) {
        let sample = LocationSample(
            timestamp: location.timestamp,
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            horizontalAccuracy: location.horizontalAccuracy,
            verticalAccuracy: location.verticalAccuracy,
            altitude: location.altitude,
            speed: location.speed,
            course: location.course,
            source: source
        )
        context.insert(sample)
        markPendingInsert()
    }

    func recordVisit(_ visit: CLVisit) {
        let departure = visit.departureDate == Date.distantFuture ? nil : visit.departureDate
        let record = VisitRecord(
            arrivalDate: visit.arrivalDate,
            departureDate: departure,
            latitude: visit.coordinate.latitude,
            longitude: visit.coordinate.longitude,
            horizontalAccuracy: visit.horizontalAccuracy
        )
        context.insert(record)
        markPendingInsert()
    }

    func recordDeviceMotion(_ motion: CMDeviceMotion) {
        recordMotion(
            timestamp: Date(),
            accX: motion.userAcceleration.x,
            accY: motion.userAcceleration.y,
            accZ: motion.userAcceleration.z,
            rotationX: motion.rotationRate.x,
            rotationY: motion.rotationRate.y,
            rotationZ: motion.rotationRate.z
        )
    }

    func recordMotion(
        timestamp: Date,
        accX: Double,
        accY: Double,
        accZ: Double,
        rotationX: Double = 0,
        rotationY: Double = 0,
        rotationZ: Double = 0
    ) {
        let sample = MotionSample(
            timestamp: timestamp,
            accX: accX,
            accY: accY,
            accZ: accZ,
            rotationX: rotationX,
            rotationY: rotationY,
            rotationZ: rotationZ,
            altitude: latestAltitude,
            pressure: latestPressure
        )
        context.insert(sample)
        markPendingInsert()
    }

    func recordAccelerometer(_ accelerometer: CMAccelerometerData) {
        let sample = MotionSample(
            timestamp: Date(),
            accX: accelerometer.acceleration.x,
            accY: accelerometer.acceleration.y,
            accZ: accelerometer.acceleration.z,
            altitude: latestAltitude,
            pressure: latestPressure
        )
        context.insert(sample)
        markPendingInsert()
    }

    func recordAltitude(_ altitude: CMAltitudeData) {
        recordAltitude(
            timestamp: Date(),
            relativeAltitude: altitude.relativeAltitude.doubleValue,
            pressure: altitude.pressure.doubleValue
        )
    }

    func recordAltitude(timestamp: Date, relativeAltitude: Double, pressure: Double) {
        latestAltitude = relativeAltitude
        latestPressure = pressure

        let sample = AltitudeSample(
            timestamp: timestamp,
            relativeAltitude: relativeAltitude,
            pressure: pressure
        )
        context.insert(sample)
        markPendingInsert()
    }

    func flush() {
        do {
            try context.save()
            pendingInsertCount = 0
        } catch {
            AppLogger.shared.log("SwiftData save failed: \(error)", category: .sensor, level: .error)
        }
    }

    private func markPendingInsert() {
        pendingInsertCount += 1
        guard pendingInsertCount >= Self.autosaveBatchSize else { return }
        flush()
    }
}
