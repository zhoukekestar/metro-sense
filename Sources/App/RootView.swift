import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        Group {
            switch appState.phase {
            case .onboarding:
                OnboardingFlow()
            case .learning:
                LearningStatusView()
            case .calibrating, .working:
                HomeView()
            }
        }
        .animation(.easeInOut(duration: 0.25), value: appState.phase)
    }
}

#Preview("Onboarding") {
    let container = AppModelContainer.make(inMemory: true)
    RootView()
        .modelContainer(container)
        .environment(AppState.preview(phase: .onboarding))
        .environment(SensorCaptureCoordinator(modelContext: container.mainContext))
}

#Preview("Learning") {
    let container = AppModelContainer.make(inMemory: true)
    RootView()
        .modelContainer(container)
        .environment(AppState.preview(phase: .learning))
        .environment(SensorCaptureCoordinator(modelContext: container.mainContext))
}

#Preview("Working") {
    let container = AppModelContainer.make(inMemory: true)
    RootView()
        .modelContainer(container)
        .environment(AppState.preview(phase: .working))
        .environment(SensorCaptureCoordinator(modelContext: container.mainContext))
}
