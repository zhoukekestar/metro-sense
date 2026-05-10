import CoreMotion
import Foundation
import SwiftData

struct ActivitySampleRecord: Equatable {
    var startDate: Date
    var confidenceRaw: String
    var stationary: Bool
    var walking: Bool
    var running: Bool
    var automotive: Bool
    var cycling: Bool
    var unknown: Bool

    init(
        startDate: Date,
        confidenceRaw: String,
        stationary: Bool,
        walking: Bool,
        running: Bool,
        automotive: Bool,
        cycling: Bool,
        unknown: Bool
    ) {
        self.startDate = startDate
        self.confidenceRaw = confidenceRaw
        self.stationary = stationary
        self.walking = walking
        self.running = running
        self.automotive = automotive
        self.cycling = cycling
        self.unknown = unknown
    }

    init(activity: CMMotionActivity) {
        self.init(
            startDate: activity.startDate,
            confidenceRaw: Self.confidenceString(activity.confidence),
            stationary: activity.stationary,
            walking: activity.walking,
            running: activity.running,
            automotive: activity.automotive,
            cycling: activity.cycling,
            unknown: activity.unknown
        )
    }

    private static func confidenceString(_ confidence: CMMotionActivityConfidence) -> String {
        switch confidence {
        case .low:
            "low"
        case .medium:
            "medium"
        case .high:
            "high"
        @unknown default:
            "unknown"
        }
    }
}

/// Historical or live CMMotionActivity record. This is the only recent
/// system-maintained sensor history iOS exposes for this project.
@Model
final class ActivitySample {
    var startDate: Date
    var confidenceRaw: String
    var stationary: Bool
    var walking: Bool
    var running: Bool
    var automotive: Bool
    var cycling: Bool
    var unknown: Bool

    convenience init(record: ActivitySampleRecord) {
        self.init(
            startDate: record.startDate,
            confidenceRaw: record.confidenceRaw,
            stationary: record.stationary,
            walking: record.walking,
            running: record.running,
            automotive: record.automotive,
            cycling: record.cycling,
            unknown: record.unknown
        )
    }

    init(
        startDate: Date,
        confidenceRaw: String,
        stationary: Bool,
        walking: Bool,
        running: Bool,
        automotive: Bool,
        cycling: Bool,
        unknown: Bool
    ) {
        self.startDate = startDate
        self.confidenceRaw = confidenceRaw
        self.stationary = stationary
        self.walking = walking
        self.running = running
        self.automotive = automotive
        self.cycling = cycling
        self.unknown = unknown
    }
}
