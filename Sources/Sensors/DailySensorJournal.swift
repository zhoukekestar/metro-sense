import Foundation

struct SensorJournalEvent: Codable, Equatable {
    var schemaVersion: Int = 1
    var eventType: String
    var timestamp: Date
    var doubles: [String: Double]
    var strings: [String: String]
    var bools: [String: Bool]

    init(
        eventType: String,
        timestamp: Date,
        doubles: [String: Double] = [:],
        strings: [String: String] = [:],
        bools: [String: Bool] = [:]
    ) {
        self.eventType = eventType
        self.timestamp = timestamp
        self.doubles = doubles
        self.strings = strings
        self.bools = bools
    }
}

struct SensorJournalDaySummary: Codable, Equatable {
    var day: String
    var fileCount: Int
    var byteCount: Int64
}

struct SensorJournalStorageSummary: Codable, Equatable {
    var rootURL: URL
    var totalBytes: Int64
    var fileCount: Int
    var daySummaries: [SensorJournalDaySummary]

    var estimatedMotionBytesPerDayAt50Hz: Int64 {
        // Measured JSONL event size is roughly 220-320 bytes. Use 280 bytes
        // for a conservative debug-stage capacity estimate.
        Int64(50 * 60 * 60 * 24 * 280)
    }
}

protocol SensorJournalRecording: AnyObject {
    var rootDirectory: URL { get }
    func append(_ event: SensorJournalEvent)
    func flush()
    func storageSummary() -> SensorJournalStorageSummary
}

final class NullSensorJournal: SensorJournalRecording {
    let rootDirectory: URL

    init(rootDirectory: URL = URL(fileURLWithPath: "/dev/null")) {
        self.rootDirectory = rootDirectory
    }

    func append(_ event: SensorJournalEvent) {}
    func flush() {}
    func storageSummary() -> SensorJournalStorageSummary {
        SensorJournalStorageSummary(rootURL: rootDirectory, totalBytes: 0, fileCount: 0, daySummaries: [])
    }
}

final class DailySensorJournal: SensorJournalRecording {
    static let directoryName = "MetroSenseDebugData"
    static let eventsFileName = "sensor_events.jsonl"

    let rootDirectory: URL

    private let fileManager: FileManager
    private let calendar: Calendar
    private let queue = DispatchQueue(label: "com.metrosense.daily-sensor-journal")
    private let encoder: JSONEncoder

    init(rootDirectory: URL? = nil, fileManager: FileManager = .default, calendar: Calendar = .current) {
        self.fileManager = fileManager
        self.calendar = calendar
        self.rootDirectory = rootDirectory ?? Self.defaultRootDirectory(fileManager: fileManager)
        self.encoder = JSONEncoder()
        self.encoder.dateEncodingStrategy = .iso8601
        self.encoder.outputFormatting = [.sortedKeys]
    }

    static func defaultRootDirectory(fileManager: FileManager = .default) -> URL {
        let documents = (try? fileManager.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? fileManager.temporaryDirectory
        return documents.appendingPathComponent(directoryName, isDirectory: true)
    }

    func append(_ event: SensorJournalEvent) {
        queue.async { [weak self] in
            self?.write(event)
        }
    }

    func flush() {
        queue.sync {}
    }

    func storageSummary() -> SensorJournalStorageSummary {
        flush()
        var daySummaries: [SensorJournalDaySummary] = []
        var totalBytes: Int64 = 0
        var fileCount = 0

        guard let enumerator = fileManager.enumerator(
            at: rootDirectory,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return SensorJournalStorageSummary(rootURL: rootDirectory, totalBytes: 0, fileCount: 0, daySummaries: [])
        }

        var bytesByDay: [String: (files: Int, bytes: Int64)] = [:]
        for case let fileURL as URL in enumerator {
            guard (try? fileURL.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
                continue
            }
            let size = Int64((try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            let day = fileURL.deletingLastPathComponent().lastPathComponent
            let current = bytesByDay[day] ?? (0, 0)
            bytesByDay[day] = (current.files + 1, current.bytes + size)
            totalBytes += size
            fileCount += 1
        }

        daySummaries = bytesByDay
            .map { SensorJournalDaySummary(day: $0.key, fileCount: $0.value.files, byteCount: $0.value.bytes) }
            .sorted { $0.day < $1.day }

        return SensorJournalStorageSummary(
            rootURL: rootDirectory,
            totalBytes: totalBytes,
            fileCount: fileCount,
            daySummaries: daySummaries
        )
    }

    func copyDailyLogs(to destinationRoot: URL) throws {
        flush()
        guard fileManager.fileExists(atPath: rootDirectory.path) else { return }

        let destination = destinationRoot.appendingPathComponent("daily-jsonl", isDirectory: true)
        try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)

        guard let enumerator = fileManager.enumerator(
            at: rootDirectory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        for case let sourceURL as URL in enumerator {
            guard (try? sourceURL.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
                continue
            }
            let relativePath = sourceURL.path.replacingOccurrences(of: rootDirectory.path + "/", with: "")
            let targetURL = destination.appendingPathComponent(relativePath)
            try fileManager.createDirectory(at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fileManager.fileExists(atPath: targetURL.path) {
                try fileManager.removeItem(at: targetURL)
            }
            try fileManager.copyItem(at: sourceURL, to: targetURL)
        }
    }

    private func write(_ event: SensorJournalEvent) {
        do {
            let dayDirectory = rootDirectory.appendingPathComponent(dayString(for: event.timestamp), isDirectory: true)
            try fileManager.createDirectory(at: dayDirectory, withIntermediateDirectories: true)
            let fileURL = dayDirectory.appendingPathComponent(Self.eventsFileName)
            let data = try encoder.encode(event) + Data([0x0A])

            if fileManager.fileExists(atPath: fileURL.path) {
                let handle = try FileHandle(forWritingTo: fileURL)
                try handle.seekToEnd()
                try handle.write(contentsOf: data)
                try handle.close()
            } else {
                try data.write(to: fileURL, options: .atomic)
            }
        } catch {
            AppLogger.shared.log("Daily sensor journal write failed: \(error)", category: .sensor, level: .error)
        }
    }

    private func dayString(for date: Date) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }
}
