import CoreMotion
import Foundation

enum HistoricalActivityImportStatus: String, Equatable {
    case imported
    case unavailable
    case failed
}

struct HistoricalActivityImportResult: Equatable {
    var status: HistoricalActivityImportStatus
    var requestedStart: Date
    var requestedEnd: Date
    var importedCount: Int
    var summary: ActivityInferenceSummary
    var message: String
}

protocol HistoricalActivityQuerying {
    var isActivityAvailable: Bool { get }
    func queryActivities(from start: Date, to end: Date) async -> (activities: [ActivitySampleRecord], error: Error?)
}

final class CoreMotionHistoricalActivityQuery: HistoricalActivityQuerying {
    private let manager = CMMotionActivityManager()

    var isActivityAvailable: Bool {
        CMMotionActivityManager.isActivityAvailable()
    }

    func queryActivities(from start: Date, to end: Date) async -> (activities: [ActivitySampleRecord], error: Error?) {
        await withCheckedContinuation { continuation in
            manager.queryActivityStarting(from: start, to: end, to: .main) { activities, error in
                continuation.resume(returning: ((activities ?? []).map(ActivitySampleRecord.init(activity:)), error))
            }
        }
    }
}

@MainActor
final class HistoricalActivityImporter {
    private let store: SensorSampleStore
    private let queryClient: HistoricalActivityQuerying

    init(store: SensorSampleStore, queryClient: HistoricalActivityQuerying = CoreMotionHistoricalActivityQuery()) {
        self.store = store
        self.queryClient = queryClient
    }

    func importRecentActivity(days: Int = 7, now: Date = Date()) async -> HistoricalActivityImportResult {
        let clampedDays = min(max(days, 1), 14)
        let start = Calendar.current.date(byAdding: .day, value: -clampedDays, to: now) ?? now.addingTimeInterval(-Double(clampedDays) * 86_400)

        guard queryClient.isActivityAvailable else {
            return HistoricalActivityImportResult(
                status: .unavailable,
                requestedStart: start,
                requestedEnd: now,
                importedCount: 0,
                summary: ActivityInferenceSummary(totalPeriods: 0, highConfidencePeriods: 0, walkingSegments: 0, automotiveSegments: 0, commuteLikeTransitions: 0),
                message: "系统不支持历史 Activity 数据。iOS 不提供未被本 App 采集的原始加速度、陀螺仪、气压或定位历史。"
            )
        }

        let response = await queryClient.queryActivities(from: start, to: now)
        if let error = response.error {
            return HistoricalActivityImportResult(
                status: .failed,
                requestedStart: start,
                requestedEnd: now,
                importedCount: 0,
                summary: ActivityInferenceSummary(totalPeriods: 0, highConfidencePeriods: 0, walkingSegments: 0, automotiveSegments: 0, commuteLikeTransitions: 0),
                message: "历史 Activity 导入失败: \(error.localizedDescription)"
            )
        }

        let records = response.activities
        let importedCount = store.recordActivities(records)
        store.flush()
        let periods = records.map(ActivityPeriod.init(record:))
        let summary = MotionActivityAnalyzer.summarize(periods)

        return HistoricalActivityImportResult(
            status: .imported,
            requestedStart: start,
            requestedEnd: now,
            importedCount: importedCount,
            summary: summary,
            message: "已导入最近 \(clampedDays) 天系统 Activity 分类。原始传感器历史无法由 iOS 回补，只能从现在开始由 App 自己记录。"
        )
    }
}
