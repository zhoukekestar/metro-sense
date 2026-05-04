import SwiftUI
import SwiftData

@main
struct MetroSenseApp: App {
    let modelContainer: ModelContainer
    @State private var appState = AppState()
    @State private var sensorCapture: SensorCaptureCoordinator

    init() {
        let container = AppModelContainer.make()
        self.modelContainer = container
        _sensorCapture = State(initialValue: SensorCaptureCoordinator(modelContext: container.mainContext))
        AppLogger.shared.log("App launched", category: .lifecycle)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modelContainer(modelContainer)
                .environment(appState)
                .environment(sensorCapture)
                .task {
                    sensorCapture.sync(with: appState.phase)
                }
                .onChange(of: appState.phase) { _, newPhase in
                    sensorCapture.sync(with: newPhase)
                }
        }
    }
}
