import SwiftUI
import UIKit
import XCTest
@testable import MetroSense

@MainActor
final class ViewRenderingTests: XCTestCase {
    func test_rootViewRendersAllPrimaryPhases() {
        renderRoot(phase: .onboarding)
        renderRoot(phase: .learning)
        renderRoot(phase: .calibrating)
        renderRoot(phase: .working)
    }

    func test_standaloneOnboardingViewsRender() {
        render(WelcomeView(onContinue: {}))
        render(PermissionsView(onComplete: {}))
    }

    func test_sensorDashboardRendersWithSeededData() throws {
        let container = AppModelContainer.make(inMemory: true)
        let coordinator = SensorCaptureCoordinator(modelContext: container.mainContext)
        _ = try MockSensorDataSeeder.seed(days: 1, context: container.mainContext, store: SensorSampleStore(context: container.mainContext, journal: NullSensorJournal()))

        render(
            SensorDashboardView()
                .modelContainer(container)
                .environment(AppState.preview(phase: .learning))
                .environment(coordinator)
        )
    }

    private func renderRoot(phase: AppState.Phase) {
        let container = AppModelContainer.make(inMemory: true)
        render(
            RootView()
                .modelContainer(container)
                .environment(AppState.preview(phase: phase))
                .environment(SensorCaptureCoordinator(modelContext: container.mainContext))
        )
    }

    private func render<V: View>(_ view: V) {
        let controller = UIHostingController(rootView: view)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.loadViewIfNeeded()
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        window.isHidden = true
    }
}
