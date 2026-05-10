import Foundation

struct ActivityPeriod: Equatable {
    var startDate: Date
    var confidenceRaw: String
    var stationary: Bool
    var walking: Bool
    var running: Bool
    var automotive: Bool
    var cycling: Bool
    var unknown: Bool
}

struct ActivityInferenceSummary: Equatable {
    var totalPeriods: Int
    var highConfidencePeriods: Int
    var walkingSegments: Int
    var automotiveSegments: Int
    var commuteLikeTransitions: Int
}

enum MotionActivityAnalyzer {
    static func summarize(_ periods: [ActivityPeriod], maxTransitionGap: TimeInterval = 3 * 60 * 60) -> ActivityInferenceSummary {
        let sorted = periods.sorted { $0.startDate < $1.startDate }

        return ActivityInferenceSummary(
            totalPeriods: sorted.count,
            highConfidencePeriods: sorted.filter { $0.confidenceRaw == "high" }.count,
            walkingSegments: countSegments(in: sorted, matching: \.walking),
            automotiveSegments: countSegments(in: sorted, matching: \.automotive),
            commuteLikeTransitions: countCommuteLikeTransitions(in: sorted, maxTransitionGap: maxTransitionGap)
        )
    }

    private static func countSegments(
        in periods: [ActivityPeriod],
        matching keyPath: KeyPath<ActivityPeriod, Bool>
    ) -> Int {
        var count = 0
        var wasActive = false
        for period in periods {
            let isActive = period[keyPath: keyPath]
            if isActive && !wasActive {
                count += 1
            }
            wasActive = isActive
        }
        return count
    }

    private static func countCommuteLikeTransitions(
        in periods: [ActivityPeriod],
        maxTransitionGap: TimeInterval
    ) -> Int {
        var count = 0
        var state: TransitionState = .waitingForWalk
        var firstWalkDate: Date?
        var vehicleDate: Date?

        for period in periods {
            switch state {
            case .waitingForWalk:
                if period.walking || period.running {
                    firstWalkDate = period.startDate
                    state = .waitingForVehicle
                }
            case .waitingForVehicle:
                if let walkDate = firstWalkDate, period.startDate.timeIntervalSince(walkDate) > maxTransitionGap {
                    state = .waitingForWalk
                    selfReset(&firstWalkDate, &vehicleDate)
                } else if period.automotive {
                    vehicleDate = period.startDate
                    state = .waitingForFinalWalk
                }
            case .waitingForFinalWalk:
                if let vehicleStartDate = vehicleDate, period.startDate.timeIntervalSince(vehicleStartDate) > maxTransitionGap {
                    state = .waitingForWalk
                    selfReset(&firstWalkDate, &vehicleDate)
                } else if period.walking || period.running {
                    count += 1
                    state = .waitingForWalk
                    selfReset(&firstWalkDate, &vehicleDate)
                }
            }
        }

        return count
    }

    private static func selfReset(_ firstWalkDate: inout Date?, _ vehicleDate: inout Date?) {
        firstWalkDate = nil
        vehicleDate = nil
    }

    private enum TransitionState {
        case waitingForWalk
        case waitingForVehicle
        case waitingForFinalWalk
    }
}

extension ActivityPeriod {
    init(record: ActivitySampleRecord) {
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

    init(sample: ActivitySample) {
        self.init(
            startDate: sample.startDate,
            confidenceRaw: sample.confidenceRaw,
            stationary: sample.stationary,
            walking: sample.walking,
            running: sample.running,
            automotive: sample.automotive,
            cycling: sample.cycling,
            unknown: sample.unknown
        )
    }
}
