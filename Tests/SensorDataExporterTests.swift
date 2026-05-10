import XCTest
@testable import MetroSense

@MainActor
final class SensorDataExporterTests: XCTestCase {
    private var tempRoot: URL!

    override func setUp() {
        super.setUp()
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("metrosense-export-tests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
        tempRoot = nil
        super.tearDown()
    }

    func test_exportAll_writesCombinedAndPerTypeFiles() throws {
        let container = AppModelContainer.make(inMemory: true)
        let context = container.mainContext
        let journal = DailySensorJournal(rootDirectory: tempRoot)
        let store = SensorSampleStore(context: context, journal: journal)
        _ = try MockSensorDataSeeder.seed(days: 1, context: context, store: store)

        let combinedURL = try SensorDataExporter.exportAll(from: context, journal: journal)
        defer { try? FileManager.default.removeItem(at: combinedURL.deletingLastPathComponent()) }
        let exportDir = combinedURL.deletingLastPathComponent()
        let exportedFiles = try FileManager.default.subpathsOfDirectory(atPath: exportDir.path)

        XCTAssertTrue(FileManager.default.fileExists(atPath: combinedURL.path))
        XCTAssertTrue(exportedFiles.contains("motion_samples.csv"))
        XCTAssertTrue(exportedFiles.contains("location_samples.csv"))
        XCTAssertTrue(exportedFiles.contains("altitude_samples.csv"))
        XCTAssertTrue(exportedFiles.contains("activity_samples.csv"))
        XCTAssertTrue(exportedFiles.contains("storage_summary.json"))
        XCTAssertTrue(exportedFiles.contains { $0.hasPrefix("daily-jsonl/") && $0.hasSuffix(DailySensorJournal.eventsFileName) })
    }
}
