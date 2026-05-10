import Foundation
import SwiftData

enum SensorDataExporter {
    static func exportAll(from context: ModelContext, journal: DailySensorJournal = DailySensorJournal()) throws -> URL {
        journal.flush()
        let exportDir = try makeExportDirectory()

        try writeMotionSamples(from: context, to: exportDir.appendingPathComponent("motion_samples.csv"))
        try writeAltitudeSamples(from: context, to: exportDir.appendingPathComponent("altitude_samples.csv"))
        try writeLocationSamples(from: context, to: exportDir.appendingPathComponent("location_samples.csv"))
        try writeVisitRecords(from: context, to: exportDir.appendingPathComponent("visit_records.csv"))
        try writeActivitySamples(from: context, to: exportDir.appendingPathComponent("activity_samples.csv"))
        try writeTripRecords(from: context, to: exportDir.appendingPathComponent("trip_records.csv"))
        try journal.copyDailyLogs(to: exportDir)
        try writeStorageSummary(journal.storageSummary(), to: exportDir.appendingPathComponent("storage_summary.json"))
        let combinedURL = exportDir.appendingPathComponent("all_sensor_events.csv")
        try writeCombinedSensorEvents(from: context, to: combinedURL)

        AppLogger.shared.log("Sensor export written to \(exportDir.path)", category: .sensor)
        return combinedURL
    }

    private static func writeMotionSamples(from context: ModelContext, to url: URL) throws {
        let descriptor = FetchDescriptor<MotionSample>(sortBy: [SortDescriptor(\.timestamp)])
        let rows = try context.fetch(descriptor).map { sample in
            [
                sample.timestamp.iso8601String,
                sample.accX.csvField,
                sample.accY.csvField,
                sample.accZ.csvField,
                sample.rotationX.csvField,
                sample.rotationY.csvField,
                sample.rotationZ.csvField,
                sample.altitude.csvField,
                sample.pressure.csvField,
                sample.tripID?.uuidString ?? ""
            ]
        }
        try CSV.write(
            headers: ["timestamp", "acc_x", "acc_y", "acc_z", "rotation_x", "rotation_y", "rotation_z", "relative_altitude_m", "pressure_kpa", "trip_id"],
            rows: rows,
            to: url
        )
    }

    private static func writeAltitudeSamples(from context: ModelContext, to url: URL) throws {
        let descriptor = FetchDescriptor<AltitudeSample>(sortBy: [SortDescriptor(\.timestamp)])
        let rows = try context.fetch(descriptor).map { sample in
            [
                sample.timestamp.iso8601String,
                sample.relativeAltitude.csvField,
                sample.pressure.csvField,
                sample.tripID?.uuidString ?? ""
            ]
        }
        try CSV.write(
            headers: ["timestamp", "relative_altitude_m", "pressure_kpa", "trip_id"],
            rows: rows,
            to: url
        )
    }

    private static func writeLocationSamples(from context: ModelContext, to url: URL) throws {
        let descriptor = FetchDescriptor<LocationSample>(sortBy: [SortDescriptor(\.timestamp)])
        let rows = try context.fetch(descriptor).map { sample in
            [
                sample.timestamp.iso8601String,
                sample.latitude.csvField,
                sample.longitude.csvField,
                sample.horizontalAccuracy.csvField,
                sample.verticalAccuracy.csvField,
                sample.altitude.csvField,
                sample.speed.csvField,
                sample.course.csvField,
                sample.sourceRaw,
                sample.tripID?.uuidString ?? ""
            ]
        }
        try CSV.write(
            headers: ["timestamp", "latitude", "longitude", "horizontal_accuracy_m", "vertical_accuracy_m", "altitude_m", "speed_mps", "course_deg", "source", "trip_id"],
            rows: rows,
            to: url
        )
    }

    private static func writeVisitRecords(from context: ModelContext, to url: URL) throws {
        let descriptor = FetchDescriptor<VisitRecord>(sortBy: [SortDescriptor(\.arrivalDate)])
        let rows = try context.fetch(descriptor).map { visit in
            [
                visit.id.uuidString,
                visit.arrivalDate.iso8601String,
                visit.departureDate?.iso8601String ?? "",
                visit.latitude.csvField,
                visit.longitude.csvField,
                visit.horizontalAccuracy.csvField
            ]
        }
        try CSV.write(
            headers: ["id", "arrival_date", "departure_date", "latitude", "longitude", "horizontal_accuracy_m"],
            rows: rows,
            to: url
        )
    }

    private static func writeActivitySamples(from context: ModelContext, to url: URL) throws {
        let descriptor = FetchDescriptor<ActivitySample>(sortBy: [SortDescriptor(\.startDate)])
        let rows = try context.fetch(descriptor).map { sample in
            [
                sample.startDate.iso8601String,
                "\(sample.confidenceRaw)",
                sample.stationary.description,
                sample.walking.description,
                sample.running.description,
                sample.automotive.description,
                sample.cycling.description,
                sample.unknown.description
            ]
        }
        try CSV.write(
            headers: ["start_date", "confidence", "stationary", "walking", "running", "automotive", "cycling", "unknown"],
            rows: rows,
            to: url
        )
    }

    private static func writeTripRecords(from context: ModelContext, to url: URL) throws {
        let descriptor = FetchDescriptor<TripRecord>(sortBy: [SortDescriptor(\.startTime)])
        let rows = try context.fetch(descriptor).map { trip in
            [
                trip.id.uuidString,
                trip.startTime.iso8601String,
                trip.endTime?.iso8601String ?? "",
                trip.startStationID ?? "",
                trip.endStationID ?? "",
                trip.predictedEndStationID ?? "",
                "\(trip.stationCount)",
                trip.directionRaw,
                trip.feedbackRaw ?? "",
                trip.notes ?? ""
            ]
        }
        try CSV.write(
            headers: ["id", "start_time", "end_time", "start_station_id", "end_station_id", "predicted_end_station_id", "station_count", "direction", "feedback", "notes"],
            rows: rows,
            to: url
        )
    }

    private static func writeCombinedSensorEvents(from context: ModelContext, to url: URL) throws {
        var rows: [(Date, [String])] = []

        let motionDescriptor = FetchDescriptor<MotionSample>(sortBy: [SortDescriptor(\.timestamp)])
        rows += try context.fetch(motionDescriptor).map { sample in
            (
                sample.timestamp,
                [
                    "motion",
                    sample.timestamp.iso8601String,
                    "", "", "", "", "", "", "",
                    sample.accX.csvField,
                    sample.accY.csvField,
                    sample.accZ.csvField,
                    sample.rotationX.csvField,
                    sample.rotationY.csvField,
                    sample.rotationZ.csvField,
                    sample.altitude.csvField,
                    sample.pressure.csvField,
                    "",
                    sample.tripID?.uuidString ?? ""
                ]
            )
        }

        let altitudeDescriptor = FetchDescriptor<AltitudeSample>(sortBy: [SortDescriptor(\.timestamp)])
        rows += try context.fetch(altitudeDescriptor).map { sample in
            (
                sample.timestamp,
                [
                    "altitude",
                    sample.timestamp.iso8601String,
                    "", "", "", "", "", "", "",
                    "", "", "", "", "", "",
                    sample.relativeAltitude.csvField,
                    sample.pressure.csvField,
                    "",
                    sample.tripID?.uuidString ?? ""
                ]
            )
        }

        let locationDescriptor = FetchDescriptor<LocationSample>(sortBy: [SortDescriptor(\.timestamp)])
        rows += try context.fetch(locationDescriptor).map { sample in
            (
                sample.timestamp,
                [
                    "location",
                    sample.timestamp.iso8601String,
                    sample.latitude.csvField,
                    sample.longitude.csvField,
                    sample.horizontalAccuracy.csvField,
                    sample.verticalAccuracy.csvField,
                    sample.altitude.csvField,
                    sample.speed.csvField,
                    sample.course.csvField,
                    "", "", "", "", "", "", "", "",
                    sample.sourceRaw,
                    sample.tripID?.uuidString ?? ""
                ]
            )
        }

        let visitDescriptor = FetchDescriptor<VisitRecord>(sortBy: [SortDescriptor(\.arrivalDate)])
        rows += try context.fetch(visitDescriptor).map { visit in
            (
                visit.arrivalDate,
                [
                    "visit",
                    visit.arrivalDate.iso8601String,
                    visit.latitude.csvField,
                    visit.longitude.csvField,
                    visit.horizontalAccuracy.csvField,
                    "", "", "", "",
                    "", "", "", "", "", "", "", "",
                    visit.departureDate?.iso8601String ?? "",
                    visit.id.uuidString
                ]
            )
        }

        let activityDescriptor = FetchDescriptor<ActivitySample>(sortBy: [SortDescriptor(\.startDate)])
        rows += try context.fetch(activityDescriptor).map { activity in
            (
                activity.startDate,
                [
                    "activity",
                    activity.startDate.iso8601String,
                    "", "", "", "", "", "", "",
                    "", "", "", "", "", "", "", "",
                    [
                        "confidence=\(activity.confidenceRaw)",
                        "stationary=\(activity.stationary)",
                        "walking=\(activity.walking)",
                        "running=\(activity.running)",
                        "automotive=\(activity.automotive)",
                        "cycling=\(activity.cycling)",
                        "unknown=\(activity.unknown)"
                    ].joined(separator: ";"),
                    ""
                ]
            )
        }

        try CSV.write(
            headers: [
                "record_type",
                "timestamp",
                "latitude",
                "longitude",
                "horizontal_accuracy_m",
                "vertical_accuracy_m",
                "altitude_m",
                "speed_mps",
                "course_deg",
                "acc_x",
                "acc_y",
                "acc_z",
                "rotation_x",
                "rotation_y",
                "rotation_z",
                "relative_altitude_m",
                "pressure_kpa",
                "source_or_departure_date",
                "record_id_or_trip_id"
            ],
            rows: rows.sorted { $0.0 < $1.0 }.map(\.1),
            to: url
        )
    }

    private static func writeStorageSummary(_ summary: SensorJournalStorageSummary, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(summary)
        try data.write(to: url, options: .atomic)
    }

    private static func makeExportDirectory() throws -> URL {
        let base = try FileManager.default.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let root = base.appendingPathComponent("MetroSenseExports", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let dir = root.appendingPathComponent("metrosense-export-\(Date().filenameTimestamp)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}

private enum CSV {
    static func write(headers: [String], rows: [[String]], to url: URL) throws {
        let lines = ([headers] + rows).map { row in
            row.map(escape).joined(separator: ",")
        }
        try lines.joined(separator: "\n").appending("\n").write(to: url, atomically: true, encoding: .utf8)
    }

    private static func escape(_ field: String) -> String {
        guard field.contains(",") || field.contains("\"") || field.contains("\n") else {
            return field
        }
        return "\"\(field.replacingOccurrences(of: "\"", with: "\"\""))\""
    }
}

private extension Date {
    var iso8601String: String {
        ISO8601DateFormatter.metrosense.string(from: self)
    }

    var filenameTimestamp: String {
        FilenameDateFormatter.shared.string(from: self)
    }
}

private extension ISO8601DateFormatter {
    static let metrosense: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
}

private enum FilenameDateFormatter {
    static let shared: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter
    }()
}

private extension Double {
    var csvField: String {
        String(format: "%.8f", locale: Locale(identifier: "en_US_POSIX"), self)
    }
}

private extension Optional where Wrapped == Double {
    var csvField: String {
        switch self {
        case .some(let value):
            return value.csvField
        case .none:
            return ""
        }
    }
}
