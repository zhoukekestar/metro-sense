import SwiftUI

struct OnboardingFlow: View {
    @Environment(AppState.self) private var appState
    @State private var step: Step = .welcome

    enum Step {
        case welcome
        case permissions
    }

    var body: some View {
        Group {
            switch step {
            case .welcome:
                WelcomeView(onContinue: { step = .permissions })
            case .permissions:
                PermissionsView(onComplete: {
                    appState.markOnboardingComplete()
                })
            }
        }
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.2), value: step)
    }
}

#Preview {
    OnboardingFlow().environment(AppState.preview(phase: .onboarding))
}
