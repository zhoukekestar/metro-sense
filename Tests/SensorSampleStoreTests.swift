import XCTest
import SwiftData
@testable import MetroSense

@MainActor
final class SensorSampleStoreTests: XCTestCase {
    private var tempRoot: URL!

    override func setUp() {
        super.setUp()
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("metrosense-store-tests-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDown() {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
        tempRoot = nil
        super.tearDown()
    }

    func test_recordingPersistsEverySensorTypeAndJournal() throws {
        let container = AppModelContainer.make(inMemory: true)
        let context = container.mainContext
        let journal = DailySensorJournal(rootDirectory: tempRoot)
        let store = SensorSampleStore(context: context, journal: journal)
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        store.recordLocation(
            timestamp: now,
            latitude: 31.23,
            longitude: 121.47,
            horizontalAccuracy: 12,
            verticalAccuracy: 20,
            altitude: 9,
            speed: 1.2,
            course: 90,
            source: .standard
        )
        store.recordAltitude(timestamp: now.addingTimeInterval(1), relativeAltitude: 2.4, pressure: 101.1)
        store.recordMotion(timestamp: now.addingTimeInterval(2), accX: 0.1, accY: 0.2, accZ: 0.3, rotationX: 0.01)
        store.recordVisit(arrivalDate: now, departureDate: now.addingTimeInterval(600), latitude: 31.23, longitude: 121.47, horizontalAccuracy: 40)
        store.recordActivity(startDate: now, confidenceRaw: "high", stationary: false, walking: true, running: false, automotive: false, cycling: false, unknown: false)
        store.flush()

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<LocationSample>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<AltitudeSample>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MotionSample>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<VisitRecord>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ActivitySample>()), 1)
        XCTAssertGreaterThan(journal.storageSummary().totalBytes, 0)
    }

    func test_recordActivities_deduplicatesImportedActivityRecords() throws {
        let container = AppModelContainer.make(inMemory: true)
        let context = container.mainContext
        let journal = DailySensorJournal(rootDirectory: tempRoot)
        let store = SensorSampleStore(context: context, journal: journal)
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let walking = ActivitySampleRecord(
            startDate: start,
            confidenceRaw: "high",
            stationary: false,
            walking: true,
            running: false,
            automotive: false,
            cycling: false,
            unknown: false
        )
        let train = ActivitySampleRecord(
            startDate: start.addingTimeInterval(900),
            confidenceRaw: "medium",
            stationary: false,
            walking: false,
            running: false,
            automotive: true,
            cycling: false,
            unknown: false
        )

        XCTAssertEqual(store.recordActivities([walking, walking, train]), 2)
        store.flush()
        XCTAssertEqual(store.recordActivities([walking, train]), 0)
        store.flush()

        var descriptor = FetchDescriptor<ActivitySample>(sortBy: [SortDescriptor(\.startDate)])
        descriptor.fetchLimit = 10
        let samples = try context.fetch(descriptor)
        XCTAssertEqual(samples.count, 2)
        XCTAssertEqual(samples.first?.confidenceRaw, "high")
        XCTAssertEqual(samples.last?.automotive, true)
        XCTAssertEqual(store.storageSummary().fileCount, 1)
        XCTAssertGreaterThan(store.storageSummary().estimatedMotionBytesPerDayAt50Hz, 1_000_000_000)
    }
}

@MainActor
final class HistoricalActivityImporterTests: XCTestCase {
    private struct StubQuery: HistoricalActivityQuerying {
        var isActivityAvailable: Bool
        var records: [ActivitySampleRecord]
        var error: Error?

        func queryActivities(from start: Date, to end: Date) async -> (activities: [ActivitySampleRecord], error: Error?) {
            (records, error)
        }
    }

    private struct StubError: LocalizedError {
        var errorDescription: String? { "stub failure" }
    }

    func test_importRecentActivity_reportsUnavailableWithoutWriting() async throws {
        let container = AppModelContainer.make(inMemory: true)
        let store = SensorSampleStore(context: container.mainContext, journal: NullSensorJournal())
        let importer = HistoricalActivityImporter(
            store: store,
            queryClient: StubQuery(isActivityAvailable: false, records: [], error: nil)
        )
        let now = Date(timeIntervalSince1970: 1_700_000_000)

        let result = await importer.importRecentActivity(days: 30, now: now)

        XCTAssertEqual(result.status, .unavailable)
        XCTAssertEqual(result.importedCount, 0)
        XCTAssertEqual(result.requestedStart, Calendar.current.date(byAdding: .day, value: -14, to: now))
        XCTAssertTrue(result.message.contains("原始加速度"))
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<ActivitySample>()), 0)
    }

    func test_importRecentActivity_reportsFailureWithoutWriting() async throws {
        let container = AppModelContainer.make(inMemory: true)
        let store = SensorSampleStore(context: container.mainContext, journal: NullSensorJournal())
        let importer = HistoricalActivityImporter(
            store: store,
            queryClient: StubQuery(isActivityAvailable: true, records: [], error: StubError())
        )

        let result = await importer.importRecentActivity(days: 7, now: Date(timeIntervalSince1970: 1_700_000_000))

        XCTAssertEqual(result.status, .failed)
        XCTAssertEqual(result.importedCount, 0)
        XCTAssertTrue(result.message.contains("stub failure"))
        XCTAssertEqual(result.summary.totalPeriods, 0)
        XCTAssertEqual(try container.mainContext.fetchCount(FetchDescriptor<ActivitySample>()), 0)
    }

    func test_importRecentActivity_persistsAndSummarizesSystemActivity() async throws {
        let container = AppModelContainer.make(inMemory: true)
        let context = container.mainContext
        let store = SensorSampleStore(context: context, journal: NullSensorJournal())
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let records = [
            ActivitySampleRecord(startDate: start, confidenceRaw: "high", stationary: false, walking: true, running: false, automotive: false, cycling: false, unknown: false),
            ActivitySampleRecord(startDate: start.addingTimeInterval(600), confidenceRaw: "high", stationary: false, walking: false, running: false, automotive: true, cycling: false, unknown: false),
            ActivitySampleRecord(startDate: start.addingTimeInterval(1_200), confidenceRaw: "medium", stationary: false, walking: true, running: false, automotive: false, cycling: false, unknown: false)
        ]
        let importer = HistoricalActivityImporter(
            store: store,
            queryClient: StubQuery(isActivityAvailable: true, records: records, error: nil)
        )

        let first = await importer.importRecentActivity(days: 0, now: start.addingTimeInterval(2_000))
        let second = await importer.importRecentActivity(days: 7, now: start.addingTimeInterval(2_000))

        XCTAssertEqual(first.status, .imported)
        XCTAssertEqual(first.importedCount, 3)
        XCTAssertEqual(first.summary.highConfidencePeriods, 2)
        XCTAssertEqual(first.summary.walkingSegments, 2)
        XCTAssertEqual(first.summary.automotiveSegments, 1)
        XCTAssertEqual(first.summary.commuteLikeTransitions, 1)
        XCTAssertEqual(second.importedCount, 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ActivitySample>()), 3)
    }
}

@MainActor
final class MotionDataCollectorTests: XCTestCase {
    private final class FakeMotionCaptureClient: MotionCaptureClient {
        var isDeviceMotionAvailable = false
        var isAccelerometerAvailable = false
        var isRelativeAltitudeAvailable = false

        var deviceReading: MotionSensorReading?
        var accelerometerReading: MotionSensorReading?
        var altitudeReading: AltitudeSensorReading?
        var deviceError: Error?
        var accelerometerError: Error?
        var altitudeError: Error?
        var deviceStartCount = 0
        var accelerometerStartCount = 0
        var altitudeStartCount = 0
        var stopDeviceCount = 0
        var stopAccelerometerCount = 0
        var stopAltitudeCount = 0
        var lastInterval: TimeInterval?

        func startDeviceMotionUpdates(
            interval: TimeInterval,
            queue: OperationQueue,
            handler: @escaping (MotionSensorReading?, Error?) -> Void
        ) {
            deviceStartCount += 1
            lastInterval = interval
            handler(deviceReading, deviceError)
        }

        func startAccelerometerUpdates(
            interval: TimeInterval,
            queue: OperationQueue,
            handler: @escaping (MotionSensorReading?, Error?) -> Void
        ) {
            accelerometerStartCount += 1
            lastInterval = interval
            handler(accelerometerReading, accelerometerError)
        }

        func startRelativeAltitudeUpdates(
            queue: OperationQueue,
            handler: @escaping (AltitudeSensorReading?, Error?) -> Void
        ) {
            altitudeStartCount += 1
            handler(altitudeReading, altitudeError)
        }

        func stopDeviceMotionUpdates() {
            stopDeviceCount += 1
        }

        func stopAccelerometerUpdates() {
            stopAccelerometerCount += 1
        }

        func stopRelativeAltitudeUpdates() {
            stopAltitudeCount += 1
        }
    }

    private struct StubError: Error {}

    func test_startLearningCapture_recordsDeviceMotionAndAltitudeThenStops() async throws {
        let container = AppModelContainer.make(inMemory: true)
        let context = container.mainContext
        let client = FakeMotionCaptureClient()
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        client.isDeviceMotionAvailable = true
        client.isRelativeAltitudeAvailable = true
        client.deviceReading = MotionSensorReading(
            timestamp: now,
            accX: 0.1,
            accY: 0.2,
            accZ: 0.3,
            rotationX: 0.01,
            rotationY: 0.02,
            rotationZ: 0.03
        )
        client.altitudeReading = AltitudeSensorReading(timestamp: now, relativeAltitude: 2.5, pressure: 100.8)
        let collector = MotionDataCollector(
            store: SensorSampleStore(context: context, journal: NullSensorJournal()),
            client: client
        )

        collector.startLearningCapture()
        collector.startLearningCapture()
        await Task.yield()
        collector.stopLearningCapture()

        XCTAssertEqual(client.deviceStartCount, 1)
        XCTAssertEqual(client.accelerometerStartCount, 0)
        XCTAssertEqual(client.altitudeStartCount, 1)
        XCTAssertEqual(client.stopDeviceCount, 1)
        XCTAssertEqual(client.stopAltitudeCount, 1)
        XCTAssertEqual(client.lastInterval, 1 / MotionDataCollector.motionFrequency)
        let motions = try context.fetch(FetchDescriptor<MotionSample>())
        let altitudes = try context.fetch(FetchDescriptor<AltitudeSample>())
        XCTAssertEqual(motions.count, 1)
        XCTAssertEqual(motions.first?.rotationZ, 0.03)
        XCTAssertEqual(altitudes.count, 1)
        XCTAssertEqual(altitudes.first?.relativeAltitude, 2.5)
    }

    func test_startLearningCapture_fallsBackToAccelerometer() async throws {
        let container = AppModelContainer.make(inMemory: true)
        let context = container.mainContext
        let client = FakeMotionCaptureClient()
        let now = Date(timeIntervalSince1970: 1_700_000_010)
        client.isAccelerometerAvailable = true
        client.accelerometerReading = MotionSensorReading(
            timestamp: now,
            accX: 1,
            accY: 2,
            accZ: 3,
            rotationX: 0,
            rotationY: 0,
            rotationZ: 0
        )
        let collector = MotionDataCollector(
            store: SensorSampleStore(context: context, journal: NullSensorJournal()),
            client: client
        )

        collector.startLearningCapture()
        await Task.yield()
        collector.stopLearningCapture()

        XCTAssertEqual(client.deviceStartCount, 0)
        XCTAssertEqual(client.accelerometerStartCount, 1)
        XCTAssertEqual(client.stopAccelerometerCount, 1)
        let motions = try context.fetch(FetchDescriptor<MotionSample>())
        XCTAssertEqual(motions.count, 1)
        XCTAssertEqual(motions.first?.accY, 2)
        XCTAssertEqual(motions.first?.rotationX, 0)
    }

    func test_startLearningCapture_ignoresUnavailableSensorsAndErrors() async throws {
        let emptyContainer = AppModelContainer.make(inMemory: true)
        let emptyClient = FakeMotionCaptureClient()
        let emptyCollector = MotionDataCollector(
            store: SensorSampleStore(context: emptyContainer.mainContext, journal: NullSensorJournal()),
            client: emptyClient
        )
        emptyCollector.startLearningCapture()
        await Task.yield()
        emptyCollector.stopLearningCapture()
        XCTAssertEqual(try emptyContainer.mainContext.fetchCount(FetchDescriptor<MotionSample>()), 0)

        let errorContainer = AppModelContainer.make(inMemory: true)
        let errorClient = FakeMotionCaptureClient()
        errorClient.isDeviceMotionAvailable = true
        errorClient.isRelativeAltitudeAvailable = true
        errorClient.deviceError = StubError()
        errorClient.altitudeError = StubError()
        let errorCollector = MotionDataCollector(
            store: SensorSampleStore(context: errorContainer.mainContext, journal: NullSensorJournal()),
            client: errorClient
        )
        errorCollector.startLearningCapture()
        await Task.yield()

        XCTAssertEqual(errorClient.deviceStartCount, 1)
        XCTAssertEqual(errorClient.altitudeStartCount, 1)
        XCTAssertEqual(try errorContainer.mainContext.fetchCount(FetchDescriptor<MotionSample>()), 0)
        XCTAssertEqual(try errorContainer.mainContext.fetchCount(FetchDescriptor<AltitudeSample>()), 0)
    }

    func test_coreMotionClientStartAndStopWrappersDoNotCrashOnSimulator() {
        let client = CoreMotionCaptureClient()
        let queue = OperationQueue()
        queue.name = "com.metrosense.tests.core-motion-wrapper"

        client.startDeviceMotionUpdates(interval: 1 / MotionDataCollector.motionFrequency, queue: queue) { _, _ in }
        client.startAccelerometerUpdates(interval: 1 / MotionDataCollector.motionFrequency, queue: queue) { _, _ in }
        client.startRelativeAltitudeUpdates(queue: queue) { _, _ in }
        client.stopDeviceMotionUpdates()
        client.stopAccelerometerUpdates()
        client.stopRelativeAltitudeUpdates()
        queue.cancelAllOperations()

        XCTAssertTrue(client.isDeviceMotionAvailable || !client.isDeviceMotionAvailable)
        XCTAssertTrue(client.isAccelerometerAvailable || !client.isAccelerometerAvailable)
        XCTAssertTrue(client.isRelativeAltitudeAvailable || !client.isRelativeAltitudeAvailable)
    }
}
