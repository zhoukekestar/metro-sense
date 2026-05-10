import Foundation
import SwiftData

struct SensorDataCounts: Equatable {
    var motion: Int
    var location: Int
    var altitude: Int
    var visit: Int
    var trip: Int
    var activity: Int

    var total: Int {
        motion + location + altitude + visit + trip + activity
    }
}

struct SensorDataDiagnosticsSummary: Equatable {
    var counts: SensorDataCounts
    var journalStorage: SensorJournalStorageSummary
    var swiftDataEstimatedBytes: Int64

    var totalEstimatedBytes: Int64 {
        swiftDataEstimatedBytes + journalStorage.totalBytes
    }
}

@MainActor
enum SensorDataDiagnostics {
    static func summarize(context: ModelContext, journal: SensorJournalRecording = DailySensorJournal()) throws -> SensorDataDiagnosticsSummary {
        let counts = SensorDataCounts(
            motion: try count(MotionSample.self, in: context),
            location: try count(LocationSample.self, in: context),
            altitude: try count(AltitudeSample.self, in: context),
            visit: try count(VisitRecord.self, in: context),
            trip: try count(TripRecord.self, in: context),
            activity: try count(ActivitySample.self, in: context)
        )
        return SensorDataDiagnosticsSummary(
            counts: counts,
            journalStorage: journal.storageSummary(),
            swiftDataEstimatedBytes: estimateSwiftDataBytes(counts: counts)
        )
    }

    static func estimateSwiftDataBytes(counts: SensorDataCounts) -> Int64 {
        // Conservative per-row estimates for SQLite payload + index overhead.
        Int64(counts.motion * 160)
            + Int64(counts.location * 180)
            + Int64(counts.altitude * 96)
            + Int64(counts.visit * 128)
            + Int64(counts.trip * 160)
            + Int64(counts.activity * 96)
    }

    private static func count<T: PersistentModel>(_ model: T.Type, in context: ModelContext) throws -> Int {
        try context.fetchCount(FetchDescriptor<T>())
    }
}
