import Foundation
import CoreLocation

@MainActor
final class LocationDataCollector: NSObject {
    private let manager = CLLocationManager()
    private let store: SensorSampleStore
    private var highAccuracyRunning = false
    private var significantChangeRunning = false
    private var visitMonitoringRunning = false

    init(store: SensorSampleStore) {
        self.store = store
        super.init()
        manager.delegate = self
        manager.activityType = .fitness
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 10
        manager.pausesLocationUpdatesAutomatically = false
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = false
    }

    func startLearningCapture() {
        startBackgroundMonitors()
        startHighAccuracyUpdates()
    }

    func stopLearningCapture() {
        if highAccuracyRunning {
            manager.stopUpdatingLocation()
            highAccuracyRunning = false
        }
        if significantChangeRunning {
            manager.stopMonitoringSignificantLocationChanges()
            significantChangeRunning = false
        }
        if visitMonitoringRunning {
            manager.stopMonitoringVisits()
            visitMonitoringRunning = false
        }
        store.flush()
        AppLogger.shared.log("Location capture stopped", category: .location)
    }

    private func startBackgroundMonitors() {
        guard isAuthorizedForBackgroundCapture else {
            AppLogger.shared.log("Location capture waiting for Always authorization", category: .location)
            return
        }

        if !visitMonitoringRunning {
            manager.startMonitoringVisits()
            visitMonitoringRunning = true
            AppLogger.shared.log("CLVisit monitoring started", category: .location)
        }

        if !significantChangeRunning {
            manager.startMonitoringSignificantLocationChanges()
            significantChangeRunning = true
            AppLogger.shared.log("SLC monitoring started", category: .location)
        }
    }

    private func startHighAccuracyUpdates() {
        guard isAuthorizedForForegroundCapture else {
            AppLogger.shared.log("Precise location capture waiting for authorization", category: .location)
            return
        }
        guard !highAccuracyRunning else { return }
        manager.startUpdatingLocation()
        highAccuracyRunning = true
        AppLogger.shared.log("High-accuracy location capture started", category: .location)
    }

    private var isAuthorizedForForegroundCapture: Bool {
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            return true
        default:
            return false
        }
    }

    private var isAuthorizedForBackgroundCapture: Bool {
        manager.authorizationStatus == .authorizedAlways
    }
}

extension LocationDataCollector: @MainActor CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        AppLogger.shared.log("Collector location auth changed: \(manager.authorizationStatus.rawValue)", category: .location)
        if isAuthorizedForForegroundCapture {
            startLearningCapture()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let source: LocationSampleSource = highAccuracyRunning ? .standard : .significantChange
        for location in locations {
            store.recordLocation(location, source: source)
        }
    }

    func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        store.recordVisit(visit)
        AppLogger.shared.log(
            "Visit captured lat=\(visit.coordinate.latitude), lon=\(visit.coordinate.longitude)",
            category: .location
        )
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        AppLogger.shared.log("Location capture error: \(error)", category: .location, level: .error)
    }
}
