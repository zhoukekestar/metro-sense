import Foundation
import SwiftData

struct PlaceAnchor {
    enum Kind: String {
        case home
        case work
    }

    var kind: Kind
    var latitude: Double
    var longitude: Double
    var visitCount: Int
    var confidence: Double
}

struct CommuteSegmentCandidate {
    var direction: CommuteDirection
    var startTime: Date
    var endTime: Date
    var sampleCount: Int
}

struct PatternExtractionSummary {
    var home: PlaceAnchor
    var work: PlaceAnchor
    var segments: [CommuteSegmentCandidate]
    var patterns: [CommutePattern]
}

@MainActor
enum PatternExtractor {
    static let anchorClusterRadiusMeters = 250.0
    static let commuteAnchorRadiusMeters = 650.0

    static func extractAndPersist(from context: ModelContext, calendar: Calendar = .current) throws -> PatternExtractionSummary? {
        guard let summary = try extract(from: context, calendar: calendar) else {
            return nil
        }

        for pattern in summary.patterns {
            context.insert(pattern)
        }
        try context.save()
        AppLogger.shared.log("Persisted \(summary.patterns.count) extracted commute patterns", category: .inference)
        return summary
    }

    static func extract(from context: ModelContext, calendar: Calendar = .current) throws -> PatternExtractionSummary? {
        let visitDescriptor = FetchDescriptor<VisitRecord>(sortBy: [SortDescriptor(\.arrivalDate)])
        let visits = try context.fetch(visitDescriptor)
        guard let anchors = identifyHomeAndWork(from: visits, calendar: calendar) else {
            AppLogger.shared.log("Pattern extraction skipped: not enough visit anchors", category: .inference)
            return nil
        }

        let locationDescriptor = FetchDescriptor<LocationSample>(sortBy: [SortDescriptor(\.timestamp)])
        let locations = try context.fetch(locationDescriptor)
        let segments = extractCommuteSegments(
            from: locations,
            home: anchors.home,
            work: anchors.work,
            calendar: calendar
        )
        let patterns = buildPatterns(from: segments, anchorConfidence: min(anchors.home.confidence, anchors.work.confidence), calendar: calendar)

        return PatternExtractionSummary(
            home: anchors.home,
            work: anchors.work,
            segments: segments,
            patterns: patterns
        )
    }

    private static func identifyHomeAndWork(
        from visits: [VisitRecord],
        calendar: Calendar
    ) -> (home: PlaceAnchor, work: PlaceAnchor)? {
        guard visits.count >= 2 else { return nil }

        var clusters: [VisitCluster] = []
        for visit in visits {
            let scoring = score(visit: visit, calendar: calendar)
            if let index = clusters.firstIndex(where: { distanceMeters(from: visit, to: $0) <= anchorClusterRadiusMeters }) {
                clusters[index].absorb(visit: visit, scoring: scoring)
            } else {
                clusters.append(VisitCluster(visit: visit, scoring: scoring))
            }
        }

        guard let homeCluster = clusters.max(by: { $0.homeScore < $1.homeScore }) else { return nil }
        guard let workCluster = clusters
            .filter({ distanceMeters(from: $0, to: homeCluster) > anchorClusterRadiusMeters })
            .max(by: { $0.workScore < $1.workScore })
        else {
            return nil
        }

        let totalVisits = max(visits.count, 1)
        let home = PlaceAnchor(
            kind: .home,
            latitude: homeCluster.latitude,
            longitude: homeCluster.longitude,
            visitCount: homeCluster.visitCount,
            confidence: min(Double(homeCluster.visitCount) / Double(totalVisits), 1.0)
        )
        let work = PlaceAnchor(
            kind: .work,
            latitude: workCluster.latitude,
            longitude: workCluster.longitude,
            visitCount: workCluster.visitCount,
            confidence: min(Double(workCluster.visitCount) / Double(totalVisits), 1.0)
        )

        return (home, work)
    }

    private static func extractCommuteSegments(
        from samples: [LocationSample],
        home: PlaceAnchor,
        work: PlaceAnchor,
        calendar: Calendar
    ) -> [CommuteSegmentCandidate] {
        let samplesByDay = Dictionary(grouping: samples) { sample in
            calendar.startOfDay(for: sample.timestamp)
        }

        return samplesByDay.values.flatMap { daySamples -> [CommuteSegmentCandidate] in
            let sorted = daySamples.sorted { $0.timestamp < $1.timestamp }
            return [
                segment(in: sorted, from: home, to: work, direction: .morning),
                segment(in: sorted, from: work, to: home, direction: .evening)
            ].compactMap { $0 }
        }
        .sorted { $0.startTime < $1.startTime }
    }

    private static func segment(
        in samples: [LocationSample],
        from start: PlaceAnchor,
        to end: PlaceAnchor,
        direction: CommuteDirection
    ) -> CommuteSegmentCandidate? {
        guard let startIndex = samples.firstIndex(where: { distanceMeters(from: $0, to: start) <= commuteAnchorRadiusMeters }) else {
            return nil
        }
        guard let endIndex = samples[startIndex...].firstIndex(where: { distanceMeters(from: $0, to: end) <= commuteAnchorRadiusMeters }) else {
            return nil
        }
        guard endIndex > startIndex else { return nil }

        let sampleCount = samples[startIndex...endIndex].count
        guard sampleCount >= 2 else { return nil }

        return CommuteSegmentCandidate(
            direction: direction,
            startTime: samples[startIndex].timestamp,
            endTime: samples[endIndex].timestamp,
            sampleCount: sampleCount
        )
    }

    private static func buildPatterns(
        from segments: [CommuteSegmentCandidate],
        anchorConfidence: Double,
        calendar: Calendar
    ) -> [CommutePattern] {
        Dictionary(grouping: segments, by: \.direction).compactMap { direction, directionSegments in
            guard !directionSegments.isEmpty else { return nil }
            let minutes = directionSegments.map { minutesSinceMidnight(for: $0.startTime, calendar: calendar) }
            let averageDeparture = Int((Double(minutes.reduce(0, +)) / Double(minutes.count)).rounded())
            let sampleConfidence = min(Double(directionSegments.count) / Double(AppState.learningSampleTarget), 1.0)
            let confidence = min((sampleConfidence * 0.7) + (anchorConfidence * 0.3), 1.0)

            return CommutePattern(
                direction: direction,
                typicalDepartureMinutes: averageDeparture,
                typicalStationCount: 0,
                confidence: confidence
            )
        }
        .sorted { $0.directionRaw < $1.directionRaw }
    }

    private static func minutesSinceMidnight(for date: Date, calendar: Calendar) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return ((components.hour ?? 0) * 60) + (components.minute ?? 0)
    }

    private static func score(visit: VisitRecord, calendar: Calendar) -> VisitScoring {
        let hour = calendar.component(.hour, from: visit.arrivalDate)
        let weekday = calendar.component(.weekday, from: visit.arrivalDate)
        let isWeekday = (2...6).contains(weekday)
        let duration = max((visit.departureDate ?? visit.arrivalDate.addingTimeInterval(1_800)).timeIntervalSince(visit.arrivalDate), 300)

        let isNight = hour >= 20 || hour <= 7
        let isWorkdayBusinessHours = isWeekday && (9...18).contains(hour)

        return VisitScoring(
            homeScore: isNight ? duration : duration * 0.1,
            workScore: isWorkdayBusinessHours ? duration : duration * 0.05
        )
    }

    private static func distanceMeters(from visit: VisitRecord, to cluster: VisitCluster) -> Double {
        distanceMeters(
            latitudeA: visit.latitude,
            longitudeA: visit.longitude,
            latitudeB: cluster.latitude,
            longitudeB: cluster.longitude
        )
    }

    private static func distanceMeters(from lhs: VisitCluster, to rhs: VisitCluster) -> Double {
        distanceMeters(
            latitudeA: lhs.latitude,
            longitudeA: lhs.longitude,
            latitudeB: rhs.latitude,
            longitudeB: rhs.longitude
        )
    }

    private static func distanceMeters(from sample: LocationSample, to anchor: PlaceAnchor) -> Double {
        distanceMeters(
            latitudeA: sample.latitude,
            longitudeA: sample.longitude,
            latitudeB: anchor.latitude,
            longitudeB: anchor.longitude
        )
    }

    private static func distanceMeters(
        latitudeA: Double,
        longitudeA: Double,
        latitudeB: Double,
        longitudeB: Double
    ) -> Double {
        let earthRadius = 6_371_000.0
        let lat1 = latitudeA * .pi / 180
        let lat2 = latitudeB * .pi / 180
        let deltaLat = (latitudeB - latitudeA) * .pi / 180
        let deltaLon = (longitudeB - longitudeA) * .pi / 180
        let a = sin(deltaLat / 2) * sin(deltaLat / 2)
            + cos(lat1) * cos(lat2) * sin(deltaLon / 2) * sin(deltaLon / 2)
        return earthRadius * 2 * atan2(sqrt(a), sqrt(1 - a))
    }
}

private struct VisitScoring {
    var homeScore: TimeInterval
    var workScore: TimeInterval
}

private struct VisitCluster {
    var latitude: Double
    var longitude: Double
    var visitCount: Int
    var homeScore: TimeInterval
    var workScore: TimeInterval

    init(visit: VisitRecord, scoring: VisitScoring) {
        self.latitude = visit.latitude
        self.longitude = visit.longitude
        self.visitCount = 1
        self.homeScore = scoring.homeScore
        self.workScore = scoring.workScore
    }

    mutating func absorb(visit: VisitRecord, scoring: VisitScoring) {
        let nextCount = visitCount + 1
        latitude = ((latitude * Double(visitCount)) + visit.latitude) / Double(nextCount)
        longitude = ((longitude * Double(visitCount)) + visit.longitude) / Double(nextCount)
        visitCount = nextCount
        homeScore += scoring.homeScore
        workScore += scoring.workScore
    }
}
