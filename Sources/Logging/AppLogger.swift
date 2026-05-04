import Foundation
import os.log

/// File-backed logger that also forwards to OSLog.
///
/// Written for Phase 1 debugging — tail the log file with `Console.app`
/// after pulling it off-device, or use the share sheet in a future Settings
/// page to AirDrop the day's log to your Mac.
///
/// Daily file rotation; oldest files older than `retentionDays` are pruned
/// on first log of each day.
final class AppLogger: @unchecked Sendable {
    static let shared = AppLogger()

    enum Category: String {
        case lifecycle
        case state
        case location
        case motion
        case sensor
        case inference
        case notification
    }

    static let retentionDays = 14

    private let queue = DispatchQueue(label: "com.metrosense.logger", qos: .utility)
    private let osLog = Logger(subsystem: "com.metrosense", category: "app")
    private let logsDir: URL
    private let dateStamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()
    private let timestamp: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private init() {
        let fm = FileManager.default
        let supportDir = (try? fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? fm.temporaryDirectory
        let dir = supportDir.appendingPathComponent("Logs", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        self.logsDir = dir

        queue.async { [weak self] in self?.pruneOldLogs() }
    }

    func log(
        _ message: String,
        category: Category = .lifecycle,
        level: OSLogType = .default,
        file: String = #fileID,
        line: Int = #line
    ) {
        let now = Date()
        let ts = timestamp.string(from: now)
        let line = "\(ts) [\(category.rawValue)] [\(file):\(line)] \(message)\n"

        // OSLog (visible in Console.app while attached to debugger)
        osLog.log(level: level, "[\(category.rawValue, privacy: .public)] \(message, privacy: .public)")

        // File (durable across launches)
        queue.async { [weak self] in
            guard let self else { return }
            let url = self.todaysURL(for: now)
            self.append(line, to: url)
        }
    }

    /// Returns the current log file path for sharing / export.
    var currentLogURL: URL {
        todaysURL(for: Date())
    }

    /// All available rotated log files, newest first.
    var allLogURLs: [URL] {
        let fm = FileManager.default
        let urls = (try? fm.contentsOfDirectory(at: logsDir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return urls
            .filter { $0.pathExtension == "log" }
            .sorted { lhs, rhs in
                let l = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let r = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return l > r
            }
    }

    // MARK: - Internal

    private func todaysURL(for date: Date) -> URL {
        logsDir.appendingPathComponent("metrosense-\(dateStamp.string(from: date)).log")
    }

    private func append(_ string: String, to url: URL) {
        guard let data = string.data(using: .utf8) else { return }
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            }
        } else {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func pruneOldLogs() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: logsDir,
            includingPropertiesForKeys: [.contentModificationDateKey]
        ) else { return }
        let cutoff = Date().addingTimeInterval(-Double(Self.retentionDays) * 86_400)
        for url in files where url.pathExtension == "log" {
            let mod = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if mod < cutoff {
                try? fm.removeItem(at: url)
            }
        }
    }
}
