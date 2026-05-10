import XCTest
@testable import MetroSense

final class DailySensorJournalTests: XCTestCase {
    private var tempRoot: URL!

    override func setUp() {
        super.setUp()
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("metrosense-journal-tests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
        tempRoot = nil
        super.tearDown()
    }

    func test_append_writesDailyJSONLAndStorageSummary() throws {
        let journal = DailySensorJournal(rootDirectory: tempRoot)
        let firstDay = Date(timeIntervalSince1970: 1_700_000_000)
        let nextDay = firstDay.addingTimeInterval(86_400)

        journal.append(SensorJournalEvent(eventType: "motion", timestamp: firstDay, doubles: ["accX": 0.12]))
        journal.append(SensorJournalEvent(eventType: "location", timestamp: nextDay, doubles: ["latitude": 31.2]))
        journal.flush()

        let summary = journal.storageSummary()
        XCTAssertEqual(summary.fileCount, 2)
        XCTAssertEqual(summary.daySummaries.count, 2)
        XCTAssertGreaterThan(summary.totalBytes, 0)

        let copiedRoot = tempRoot.appendingPathComponent("export", isDirectory: true)
        try journal.copyDailyLogs(to: copiedRoot)
        let copiedFiles = try FileManager.default.subpathsOfDirectory(atPath: copiedRoot.path)
        XCTAssertTrue(copiedFiles.contains { $0.hasSuffix(DailySensorJournal.eventsFileName) })
    }
}
