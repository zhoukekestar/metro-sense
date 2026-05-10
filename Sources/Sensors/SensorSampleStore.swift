import Foundation
import CoreLocation
import CoreMotion
import SwiftData

@MainActor
final class SensorSampleStore {
    private let context: ModelContext
    private let journal: SensorJournalRecording
    private var pendingInsertCount = 0
    private var latestAltitude: Double?
    private var latestPressure: Double?

    static let autosaveBatchSize = 50

    init(context: ModelContext, journal: SensorJournalRecording = DailySensorJournal()) {
        self.context = context
        self.journal = journal
    }

    func recordLocation(_ location: CLLocation, source: LocationSampleSource) {
        recordLocation(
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
    }

    func recordLocation(
        timestamp: Date,
        latitude: Double,
        longitude: Double,
        horizontalAccuracy: Double,
        verticalAccuracy: Double,
        altitude: Double,
        speed: Double,
        course: Double,
        source: LocationSampleSource
    ) {
        let sample = LocationSample(
            timestamp: timestamp,
            latitude: latitude,
            longitude: longitude,
            horizontalAccuracy: horizontalAccuracy,
            verticalAccuracy: verticalAccuracy,
            altitude: altitude,
            speed: speed,
            course: course,
            source: source
        )
        context.insert(sample)
        journal.append(SensorJournalEvent(
            eventType: "location",
            timestamp: timestamp,
            doubles: [
                "latitude": latitude,
                "longitude": longitude,
                "horizontalAccuracy": horizontalAccuracy,
                "verticalAccuracy": verticalAccuracy,
                "altitude": altitude,
                "speed": speed,
                "course": course
            ],
            strings: ["source": source.rawValue]
        ))
        markPendingInsert()
    }

    func recordVisit(_ visit: CLVisit) {
        let departure = visit.departureDate == Date.distantFuture ? nil : visit.departureDate
        recordVisit(
            arrivalDate: visit.arrivalDate,
            departureDate: departure,
            latitude: visit.coordinate.latitude,
            longitude: visit.coordinate.longitude,
            horizontalAccuracy: visit.horizontalAccuracy
        )
    }

    func recordVisit(
        arrivalDate: Date,
        departureDate: Date?,
        latitude: Double,
        longitude: Double,
        horizontalAccuracy: Double
    ) {
        let record = VisitRecord(
            arrivalDate: arrivalDate,
            departureDate: departureDate,
            latitude: latitude,
            longitude: longitude,
            horizontalAccuracy: horizontalAccuracy
        )
        context.insert(record)

        var strings = ["id": record.id.uuidString]
        if let departureDate {
            strings["departureDate"] = ISO8601DateFormatter.metrosense.string(from: departureDate)
        }
        journal.append(SensorJournalEvent(
            eventType: "visit",
            timestamp: arrivalDate,
            doubles: [
                "latitude": latitude,
                "longitude": longitude,
                "horizontalAccuracy": horizontalAccuracy
            ],
            strings: strings
        ))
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

        var doubles: [String: Double] = [
            "accX": accX,
            "accY": accY,
            "accZ": accZ,
            "rotationX": rotationX,
            "rotationY": rotationY,
            "rotationZ": rotationZ
        ]
        if let latestAltitude {
            doubles["relativeAltitude"] = latestAltitude
        }
        if let latestPressure {
            doubles["pressure"] = latestPressure
        }
        journal.append(SensorJournalEvent(eventType: "motion", timestamp: timestamp, doubles: doubles))
        markPendingInsert()
    }

    func recordAccelerometer(_ accelerometer: CMAccelerometerData) {
        recordMotion(
            timestamp: Date(),
            accX: accelerometer.acceleration.x,
            accY: accelerometer.acceleration.y,
            accZ: accelerometer.acceleration.z
        )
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
        journal.append(SensorJournalEvent(
            eventType: "altitude",
            timestamp: timestamp,
            doubles: [
                "relativeAltitude": relativeAltitude,
                "pressure": pressure
            ]
        ))
        markPendingInsert()
    }

    func recordActivity(_ activity: ActivitySample) {
        context.insert(activity)
        appendActivityToJournal(activity)
        markPendingInsert()
    }

    func recordActivity(_ record: ActivitySampleRecord) {
        recordActivity(ActivitySample(record: record))
    }

    func recordActivity(
        startDate: Date,
        confidenceRaw: String,
        stationary: Bool,
        walking: Bool,
        running: Bool,
        automotive: Bool,
        cycling: Bool,
        unknown: Bool
    ) {
        recordActivity(ActivitySampleRecord(
            startDate: startDate,
            confidenceRaw: confidenceRaw,
            stationary: stationary,
            walking: walking,
            running: running,
            automotive: automotive,
            cycling: cycling,
            unknown: unknown
        ))
    }

    func recordActivity(_ activity: CMMotionActivity) {
        recordActivity(ActivitySampleRecord(activity: activity))
    }

    func recordActivities(_ activities: [CMMotionActivity]) -> Int {
        recordActivities(activities.map(ActivitySampleRecord.init(activity:)))
    }

    func recordActivities(_ records: [ActivitySampleRecord]) -> Int {
        var knownDates = existingActivityDates()
        var imported = 0

        for record in records where !knownDates.contains(record.startDate) {
            recordActivity(record)
            knownDates.insert(record.startDate)
            imported += 1
        }

        return imported
    }

    func flush() {
        do {
            try context.save()
            pendingInsertCount = 0
            journal.flush()
        } catch {
            AppLogger.shared.log("SwiftData save failed: \(error)", category: .sensor, level: .error)
        }
    }

    func storageSummary() -> SensorJournalStorageSummary {
        journal.storageSummary()
    }

    private func existingActivityDates() -> Set<Date> {
        do {
            return Set(try context.fetch(FetchDescriptor<ActivitySample>()).map(\.startDate))
        } catch {
            AppLogger.shared.log("Activity de-dup fetch failed: \(error)", category: .sensor, level: .error)
            return []
        }
    }

    private func appendActivityToJournal(_ activity: ActivitySample) {
        journal.append(SensorJournalEvent(
            eventType: "activity",
            timestamp: activity.startDate,
            strings: ["confidence": activity.confidenceRaw],
            bools: [
                "stationary": activity.stationary,
                "walking": activity.walking,
                "running": activity.running,
                "automotive": activity.automotive,
                "cycling": activity.cycling,
                "unknown": activity.unknown
            ]
        ))
    }

    private func markPendingInsert() {
        pendingInsertCount += 1
        guard pendingInsertCount >= Self.autosaveBatchSize else { return }
        flush()
    }

}

private extension ISO8601DateFormatter {
    static let metrosense: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
}
