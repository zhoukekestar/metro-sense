import Foundation
import CoreMotion

struct MotionSensorReading: Equatable {
    var timestamp: Date
    var accX: Double
    var accY: Double
    var accZ: Double
    var rotationX: Double
    var rotationY: Double
    var rotationZ: Double
}

struct AltitudeSensorReading: Equatable {
    var timestamp: Date
    var relativeAltitude: Double
    var pressure: Double
}

protocol MotionCaptureClient: AnyObject {
    var isDeviceMotionAvailable: Bool { get }
    var isAccelerometerAvailable: Bool { get }
    var isRelativeAltitudeAvailable: Bool { get }

    func startDeviceMotionUpdates(
        interval: TimeInterval,
        queue: OperationQueue,
        handler: @escaping (MotionSensorReading?, Error?) -> Void
    )
    func startAccelerometerUpdates(
        interval: TimeInterval,
        queue: OperationQueue,
        handler: @escaping (MotionSensorReading?, Error?) -> Void
    )
    func startRelativeAltitudeUpdates(
        queue: OperationQueue,
        handler: @escaping (AltitudeSensorReading?, Error?) -> Void
    )
    func stopDeviceMotionUpdates()
    func stopAccelerometerUpdates()
    func stopRelativeAltitudeUpdates()
}

final class CoreMotionCaptureClient: MotionCaptureClient {
    private let motionManager = CMMotionManager()
    private let altimeter = CMAltimeter()

    var isDeviceMotionAvailable: Bool {
        motionManager.isDeviceMotionAvailable
    }

    var isAccelerometerAvailable: Bool {
        motionManager.isAccelerometerAvailable
    }

    var isRelativeAltitudeAvailable: Bool {
        CMAltimeter.isRelativeAltitudeAvailable()
    }

    func startDeviceMotionUpdates(
        interval: TimeInterval,
        queue: OperationQueue,
        handler: @escaping (MotionSensorReading?, Error?) -> Void
    ) {
        motionManager.deviceMotionUpdateInterval = interval
        motionManager.startDeviceMotionUpdates(to: queue) { motion, error in
            guard let motion else {
                handler(nil, error)
                return
            }
            handler(MotionSensorReading(
                timestamp: Date(),
                accX: motion.userAcceleration.x,
                accY: motion.userAcceleration.y,
                accZ: motion.userAcceleration.z,
                rotationX: motion.rotationRate.x,
                rotationY: motion.rotationRate.y,
                rotationZ: motion.rotationRate.z
            ), error)
        }
    }

    func startAccelerometerUpdates(
        interval: TimeInterval,
        queue: OperationQueue,
        handler: @escaping (MotionSensorReading?, Error?) -> Void
    ) {
        motionManager.accelerometerUpdateInterval = interval
        motionManager.startAccelerometerUpdates(to: queue) { accelerometer, error in
            guard let accelerometer else {
                handler(nil, error)
                return
            }
            handler(MotionSensorReading(
                timestamp: Date(),
                accX: accelerometer.acceleration.x,
                accY: accelerometer.acceleration.y,
                accZ: accelerometer.acceleration.z,
                rotationX: 0,
                rotationY: 0,
                rotationZ: 0
            ), error)
        }
    }

    func startRelativeAltitudeUpdates(
        queue: OperationQueue,
        handler: @escaping (AltitudeSensorReading?, Error?) -> Void
    ) {
        altimeter.startRelativeAltitudeUpdates(to: queue) { altitude, error in
            guard let altitude else {
                handler(nil, error)
                return
            }
            handler(AltitudeSensorReading(
                timestamp: Date(),
                relativeAltitude: altitude.relativeAltitude.doubleValue,
                pressure: altitude.pressure.doubleValue
            ), error)
        }
    }

    func stopDeviceMotionUpdates() {
        motionManager.stopDeviceMotionUpdates()
    }

    func stopAccelerometerUpdates() {
        motionManager.stopAccelerometerUpdates()
    }

    func stopRelativeAltitudeUpdates() {
        altimeter.stopRelativeAltitudeUpdates()
    }
}

@MainActor
final class MotionDataCollector {
    private let client: MotionCaptureClient
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "com.metrosense.motion-capture"
        queue.qualityOfService = .utility
        return queue
    }()
    private let store: SensorSampleStore
    private var motionRunning = false
    private var altitudeRunning = false
    private var motionStopAction: (() -> Void)?

    static let motionFrequency: TimeInterval = 50

    init(store: SensorSampleStore, client: MotionCaptureClient = CoreMotionCaptureClient()) {
        self.store = store
        self.client = client
    }

    func startLearningCapture() {
        startMotionCapture()
        startAltitudeCapture()
    }

    func stopLearningCapture() {
        if motionRunning {
            motionStopAction?()
            motionStopAction = nil
            motionRunning = false
        }
        if altitudeRunning {
            client.stopRelativeAltitudeUpdates()
            altitudeRunning = false
        }
        store.flush()
        AppLogger.shared.log("Motion capture stopped", category: .motion)
    }

    private func startMotionCapture() {
        guard !motionRunning else { return }

        let interval = 1 / Self.motionFrequency
        if client.isDeviceMotionAvailable {
            client.startDeviceMotionUpdates(interval: interval, queue: queue) { [weak self] reading, error in
                Task { @MainActor in
                    self?.handleMotion(reading, error: error, sourceName: "Device motion")
                }
            }
            motionStopAction = { [client] in client.stopDeviceMotionUpdates() }
            motionRunning = true
            AppLogger.shared.log("Device motion capture started at \(Self.motionFrequency)Hz", category: .motion)
        } else if client.isAccelerometerAvailable {
            client.startAccelerometerUpdates(interval: interval, queue: queue) { [weak self] reading, error in
                Task { @MainActor in
                    self?.handleMotion(reading, error: error, sourceName: "Accelerometer")
                }
            }
            motionStopAction = { [client] in client.stopAccelerometerUpdates() }
            motionRunning = true
            AppLogger.shared.log("Accelerometer capture started at \(Self.motionFrequency)Hz", category: .motion)
        } else {
            AppLogger.shared.log("No motion sensor available", category: .motion, level: .error)
        }
    }

    private func startAltitudeCapture() {
        guard client.isRelativeAltitudeAvailable, !altitudeRunning else { return }
        client.startRelativeAltitudeUpdates(queue: queue) { [weak self] reading, error in
            Task { @MainActor in
                self?.handleAltitude(reading, error: error)
            }
        }
        altitudeRunning = true
        AppLogger.shared.log("Altimeter capture started", category: .sensor)
    }

    private func handleMotion(_ reading: MotionSensorReading?, error: Error?, sourceName: String) {
        if let error {
            AppLogger.shared.log("\(sourceName) error: \(error)", category: .motion, level: .error)
            return
        }
        guard let reading else { return }
        store.recordMotion(
            timestamp: reading.timestamp,
            accX: reading.accX,
            accY: reading.accY,
            accZ: reading.accZ,
            rotationX: reading.rotationX,
            rotationY: reading.rotationY,
            rotationZ: reading.rotationZ
        )
    }

    private func handleAltitude(_ reading: AltitudeSensorReading?, error: Error?) {
        if let error {
            AppLogger.shared.log("Altimeter error: \(error)", category: .sensor, level: .error)
            return
        }
        guard let reading else { return }
        store.recordAltitude(
            timestamp: reading.timestamp,
            relativeAltitude: reading.relativeAltitude,
            pressure: reading.pressure
        )
    }
}
