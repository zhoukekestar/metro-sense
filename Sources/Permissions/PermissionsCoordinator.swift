import Foundation
import CoreLocation
import CoreMotion
import UserNotifications
import UIKit
import Observation

/// Staged permission flow described in plan.md §5.3.
/// Each method is independent so the UI can drive them in whatever order makes sense.
@Observable
final class PermissionsCoordinator: NSObject {
    var notificationsGranted: Bool = false
    var motionGranted: Bool = false
    var locationAlwaysGranted: Bool = false

    private let locationManager = CLLocationManager()

    var allGranted: Bool {
        notificationsGranted && motionGranted && locationAlwaysGranted
    }

    override init() {
        super.init()
        locationManager.delegate = self
        refreshStatus()
    }

    // MARK: - Notifications

    @MainActor
    func requestNotifications() async {
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
            notificationsGranted = granted
            AppLogger.shared.log("Notification auth granted=\(granted)", category: .lifecycle)
        } catch {
            AppLogger.shared.log("Notification auth error: \(error)", category: .lifecycle, level: .error)
        }
    }

    // MARK: - Motion

    /// CoreMotion does not have a dedicated `requestAuthorization` API.
    /// The system prompts the first time we actually query activity data —
    /// so we issue a no-op query to trigger it, then read back the status.
    @MainActor
    func requestMotion() async {
        let manager = CMMotionActivityManager()
        let now = Date()
        await withCheckedContinuation { continuation in
            manager.queryActivityStarting(
                from: now.addingTimeInterval(-60),
                to: now,
                to: .main
            ) { _, _ in
                continuation.resume()
            }
        }
        motionGranted = CMMotionActivityManager.authorizationStatus() == .authorized
        AppLogger.shared.log("Motion auth status=\(CMMotionActivityManager.authorizationStatus().rawValue)", category: .lifecycle)
    }

    // MARK: - Location

    /// Two-step prompt: first WhenInUse, then upgrade to Always once granted.
    /// Per Apple guidelines, calling `requestAlwaysAuthorization` straight away
    /// results in only WhenInUse being offered to the user.
    func requestLocation() {
        let status = locationManager.authorizationStatus
        switch status {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            locationManager.requestAlwaysAuthorization()
        case .denied, .restricted:
            openSettings()
        case .authorizedAlways:
            break
        @unknown default:
            break
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        Task { @MainActor in
            await UIApplication.shared.open(url)
        }
    }

    // MARK: - Status

    func refreshStatus() {
        Task { [weak self] in
            guard let self else { return }
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            await MainActor.run {
                self.notificationsGranted = settings.authorizationStatus == .authorized
                self.motionGranted = CMMotionActivityManager.authorizationStatus() == .authorized
                self.locationAlwaysGranted = self.locationManager.authorizationStatus == .authorizedAlways
            }
        }
    }
}

extension PermissionsCoordinator: CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            let status = manager.authorizationStatus
            self.locationAlwaysGranted = status == .authorizedAlways
            AppLogger.shared.log("Location auth changed: \(status.rawValue)", category: .location)

            // Auto-upgrade flow: once WhenInUse is granted, prompt for Always.
            if status == .authorizedWhenInUse {
                manager.requestAlwaysAuthorization()
            }
        }
    }
}
