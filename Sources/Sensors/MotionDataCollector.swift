import Foundation
import CoreMotion

@MainActor
final class MotionDataCollector {
    private let motionManager = CMMotionManager()
    private let altimeter = CMAltimeter()
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "com.metrosense.motion-capture"
        queue.qualityOfService = .utility
        return queue
    }()
    private let store: SensorSampleStore
    private var motionRunning = false
    private var altitudeRunning = false

    static let motionFrequency: TimeInterval = 50

    init(store: SensorSampleStore) {
        self.store = store
    }

    func startLearningCapture() {
        startMotionCapture()
        startAltitudeCapture()
    }

    func stopLearningCapture() {
        if motionRunning {
            motionManager.stopDeviceMotionUpdates()
            motionManager.stopAccelerometerUpdates()
            motionRunning = false
        }
        if altitudeRunning {
            altimeter.stopRelativeAltitudeUpdates()
            altitudeRunning = false
        }
        store.flush()
        AppLogger.shared.log("Motion capture stopped", category: .motion)
    }

    private func startMotionCapture() {
        guard !motionRunning else { return }

        let interval = 1 / Self.motionFrequency
        if motionManager.isDeviceMotionAvailable {
            motionManager.deviceMotionUpdateInterval = interval
            motionManager.startDeviceMotionUpdates(to: queue) { [weak self] motion, error in
                if let error {
                    AppLogger.shared.log("Device motion error: \(error)", category: .motion, level: .error)
                    return
                }
                guard let motion else { return }
                let timestamp = Date()
                let accX = motion.userAcceleration.x
                let accY = motion.userAcceleration.y
                let accZ = motion.userAcceleration.z
                let rotationX = motion.rotationRate.x
                let rotationY = motion.rotationRate.y
                let rotationZ = motion.rotationRate.z
                Task { @MainActor in
                    self?.store.recordMotion(
                        timestamp: timestamp,
                        accX: accX,
                        accY: accY,
                        accZ: accZ,
                        rotationX: rotationX,
                        rotationY: rotationY,
                        rotationZ: rotationZ
                    )
                }
            }
            motionRunning = true
            AppLogger.shared.log("Device motion capture started at \(Self.motionFrequency)Hz", category: .motion)
        } else if motionManager.isAccelerometerAvailable {
            motionManager.accelerometerUpdateInterval = interval
            motionManager.startAccelerometerUpdates(to: queue) { [weak self] accelerometer, error in
                if let error {
                    AppLogger.shared.log("Accelerometer error: \(error)", category: .motion, level: .error)
                    return
                }
                guard let accelerometer else { return }
                let timestamp = Date()
                let accX = accelerometer.acceleration.x
                let accY = accelerometer.acceleration.y
                let accZ = accelerometer.acceleration.z
                Task { @MainActor in
                    self?.store.recordMotion(timestamp: timestamp, accX: accX, accY: accY, accZ: accZ)
                }
            }
            motionRunning = true
            AppLogger.shared.log("Accelerometer capture started at \(Self.motionFrequency)Hz", category: .motion)
        } else {
            AppLogger.shared.log("No motion sensor available", category: .motion, level: .error)
        }
    }

    private func startAltitudeCapture() {
        guard CMAltimeter.isRelativeAltitudeAvailable(), !altitudeRunning else { return }
        altimeter.startRelativeAltitudeUpdates(to: queue) { [weak self] altitude, error in
            if let error {
                AppLogger.shared.log("Altimeter error: \(error)", category: .sensor, level: .error)
                return
            }
            guard let altitude else { return }
            let timestamp = Date()
            let relativeAltitude = altitude.relativeAltitude.doubleValue
            let pressure = altitude.pressure.doubleValue
            Task { @MainActor in
                self?.store.recordAltitude(timestamp: timestamp, relativeAltitude: relativeAltitude, pressure: pressure)
            }
        }
        altitudeRunning = true
        AppLogger.shared.log("Altimeter capture started", category: .sensor)
    }
}
