import Foundation
import SwiftData

@MainActor
enum MockSensorDataSeeder {
    struct Result: Equatable {
        var days: Int
        var motionSamples: Int
        var locationSamples: Int
        var altitudeSamples: Int
        var visits: Int
        var activities: Int
        var trips: Int
    }

    static func seedSevenDays(context: ModelContext, store: SensorSampleStore? = nil, calendar: Calendar = .current) throws -> Result {
        try seed(days: 7, context: context, store: store, calendar: calendar)
    }

    static func seed(
        days: Int,
        context: ModelContext,
        store providedStore: SensorSampleStore? = nil,
        calendar: Calendar = .current
    ) throws -> Result {
        let store = providedStore ?? SensorSampleStore(context: context)
        let today = calendar.startOfDay(for: Date())
        let home = Coordinate(latitude: 31.23040, longitude: 121.47370)
        let work = Coordinate(latitude: 31.23970, longitude: 121.49980)

        var result = Result(days: days, motionSamples: 0, locationSamples: 0, altitudeSamples: 0, visits: 0, activities: 0, trips: 0)

        for dayOffset in stride(from: days - 1, through: 0, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: today) else { continue }
            let morningStart = date(on: day, hour: 8, minute: 18, calendar: calendar)
            let eveningStart = date(on: day, hour: 18, minute: 42, calendar: calendar)

            store.recordVisit(
                arrivalDate: day.addingTimeInterval(60 * 60 * 20),
                departureDate: morningStart,
                latitude: home.latitude,
                longitude: home.longitude,
                horizontalAccuracy: 80
            )
            store.recordVisit(
                arrivalDate: morningStart.addingTimeInterval(55 * 60),
                departureDate: eveningStart,
                latitude: work.latitude,
                longitude: work.longitude,
                horizontalAccuracy: 95
            )
            result.visits += 2

            result.locationSamples += seedTrip(start: home, end: work, startTime: morningStart, store: store)
            result.locationSamples += seedTrip(start: work, end: home, startTime: eveningStart, store: store)
            result.motionSamples += seedMotion(startTime: morningStart, durationMinutes: 45, store: store)
            result.motionSamples += seedMotion(startTime: eveningStart, durationMinutes: 45, store: store)
            result.altitudeSamples += seedAltitude(startTime: morningStart, store: store)
            result.altitudeSamples += seedAltitude(startTime: eveningStart, store: store)
            result.activities += seedActivities(startTime: morningStart, store: store)
            result.activities += seedActivities(startTime: eveningStart, store: store)
            result.trips += seedTrips(morningStart: morningStart, eveningStart: eveningStart, context: context)
        }

        store.flush()
        return result
    }

    private static func seedTrip(start: Coordinate, end: Coordinate, startTime: Date, store: SensorSampleStore) -> Int {
        let sampleCount = 24
        for index in 0..<sampleCount {
            let progress = Double(index) / Double(sampleCount - 1)
            let timestamp = startTime.addingTimeInterval(progress * 45 * 60)
            let latitude = start.latitude + ((end.latitude - start.latitude) * progress)
            let longitude = start.longitude + ((end.longitude - start.longitude) * progress)
            let speed = index == 0 || index == sampleCount - 1 ? 0.7 : 9.5 + sin(progress * .pi) * 4
            store.recordLocation(
                timestamp: timestamp,
                latitude: latitude,
                longitude: longitude,
                horizontalAccuracy: 18 + (progress * 12),
                verticalAccuracy: 24,
                altitude: 8 + sin(progress * .pi) * 4,
                speed: speed,
                course: 82,
                source: .standard
            )
        }
        return sampleCount
    }

    private static func seedMotion(startTime: Date, durationMinutes: Int, store: SensorSampleStore) -> Int {
        let sampleCount = durationMinutes * 6
        for index in 0..<sampleCount {
            let t = Double(index)
            let timestamp = startTime.addingTimeInterval(t * 10)
            let stationPulse = (index % 54) < 6 ? 0.18 : 0.02
            store.recordMotion(
                timestamp: timestamp,
                accX: sin(t / 3.0) * 0.04 + stationPulse,
                accY: cos(t / 5.0) * 0.03,
                accZ: sin(t / 7.0) * 0.025,
                rotationX: sin(t / 8.0) * 0.04,
                rotationY: cos(t / 9.0) * 0.03,
                rotationZ: sin(t / 11.0) * 0.02
            )
        }
        return sampleCount
    }

    private static func seedAltitude(startTime: Date, store: SensorSampleStore) -> Int {
        let sampleCount = 20
        for index in 0..<sampleCount {
            let progress = Double(index) / Double(sampleCount - 1)
            store.recordAltitude(
                timestamp: startTime.addingTimeInterval(progress * 45 * 60),
                relativeAltitude: sin(progress * .pi * 2) * 3.5,
                pressure: 101.2 - (sin(progress * .pi) * 0.08)
            )
        }
        return sampleCount
    }

    private static func seedActivities(startTime: Date, store: SensorSampleStore) -> Int {
        let activities = [
            ActivitySample(startDate: startTime.addingTimeInterval(-5 * 60), confidenceRaw: "high", stationary: false, walking: true, running: false, automotive: false, cycling: false, unknown: false),
            ActivitySample(startDate: startTime.addingTimeInterval(8 * 60), confidenceRaw: "high", stationary: false, walking: false, running: false, automotive: true, cycling: false, unknown: false),
            ActivitySample(startDate: startTime.addingTimeInterval(48 * 60), confidenceRaw: "medium", stationary: false, walking: true, running: false, automotive: false, cycling: false, unknown: false)
        ]
        activities.forEach(store.recordActivity)
        return activities.count
    }

    private static func seedTrips(morningStart: Date, eveningStart: Date, context: ModelContext) -> Int {
        let morning = TripRecord(direction: .morning, startTime: morningStart)
        morning.endTime = morningStart.addingTimeInterval(45 * 60)
        morning.stationCount = 8
        morning.feedback = .correct
        context.insert(morning)

        let evening = TripRecord(direction: .evening, startTime: eveningStart)
        evening.endTime = eveningStart.addingTimeInterval(45 * 60)
        evening.stationCount = 8
        evening.feedback = .correct
        context.insert(evening)

        return 2
    }

    private static func date(on day: Date, hour: Int, minute: Int, calendar: Calendar) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }

    private struct Coordinate {
        var latitude: Double
        var longitude: Double
    }
}
