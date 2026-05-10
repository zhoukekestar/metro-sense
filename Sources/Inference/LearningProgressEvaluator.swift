import Foundation
import SwiftData

struct LearningProgressSnapshot: Equatable {
    var validCommuteSamples: Int
    var extractedSegments: Int
    var fallbackDataDays: Int
}

@MainActor
enum LearningProgressEvaluator {
    static func evaluate(
        context: ModelContext,
        appState: AppState?,
        calendar: Calendar = .current
    ) throws -> LearningProgressSnapshot {
        let summary = try PatternExtractor.extract(from: context, calendar: calendar)
        let extractedDays = Set((summary?.segments ?? []).map { calendar.startOfDay(for: $0.startTime) }).count
        let fallbackDays = try fallbackRawDataDays(context: context, calendar: calendar)
        let validSamples = max(extractedDays, fallbackDays)

        if let appState {
            appState.setValidCommuteSamples(max(appState.validCommuteSamples, validSamples))
        }

        return LearningProgressSnapshot(
            validCommuteSamples: validSamples,
            extractedSegments: summary?.segments.count ?? 0,
            fallbackDataDays: fallbackDays
        )
    }

    private static func fallbackRawDataDays(context: ModelContext, calendar: Calendar) throws -> Int {
        let locationSamples = try context.fetch(FetchDescriptor<LocationSample>(sortBy: [SortDescriptor(\.timestamp)]))
        let motionSamples = try context.fetch(FetchDescriptor<MotionSample>(sortBy: [SortDescriptor(\.timestamp)]))
        let activities = try context.fetch(FetchDescriptor<ActivitySample>(sortBy: [SortDescriptor(\.startDate)]))

        let locationCounts = Dictionary(grouping: locationSamples) { calendar.startOfDay(for: $0.timestamp) }
            .mapValues(\.count)
        let motionCounts = Dictionary(grouping: motionSamples) { calendar.startOfDay(for: $0.timestamp) }
            .mapValues(\.count)
        let automotiveActivityDays = Set(
            activities
                .filter { $0.automotive || $0.walking }
                .map { calendar.startOfDay(for: $0.startDate) }
        )
        let allDays = Set(locationCounts.keys).union(motionCounts.keys).union(automotiveActivityDays)

        return allDays.filter { day in
            let locations = locationCounts[day] ?? 0
            let motion = motionCounts[day] ?? 0
            return locations >= 8 || motion >= 120 || automotiveActivityDays.contains(day)
        }
        .count
    }
}
