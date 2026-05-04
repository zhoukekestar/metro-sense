import SwiftUI

struct PermissionsView: View {
    @State private var coordinator = PermissionsCoordinator()
    let onComplete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                Text("授权三步")
                    .font(.largeTitle.bold())
                Text("每一步都有理由 — 我会逐个解释为什么需要")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 32)
            .padding(.horizontal)

            VStack(spacing: 12) {
                PermissionRow(
                    icon: "bell.fill",
                    title: "通知",
                    rationale: "到站时提醒你 — App 唯一的输出方式",
                    granted: coordinator.notificationsGranted,
                    action: { Task { await coordinator.requestNotifications() } }
                )

                PermissionRow(
                    icon: "figure.walk.motion",
                    title: "运动与健身",
                    rationale: "在地铁里没 GPS,靠加速度计识别列车移动来数站",
                    granted: coordinator.motionGranted,
                    action: { Task { await coordinator.requestMotion() } }
                )

                PermissionRow(
                    icon: "location.fill",
                    title: "始终允许位置",
                    rationale: "在你接近地铁站时自动唤醒 App,无需手动打开",
                    granted: coordinator.locationAlwaysGranted,
                    action: { coordinator.requestLocation() }
                )
            }
            .padding(.horizontal)

            Spacer()

            Button(action: onComplete) {
                Text(coordinator.allGranted ? "完成" : "稍后再说")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .tint(coordinator.allGranted ? .accentColor : .secondary)
            .controlSize(.large)
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .onAppear { coordinator.refreshStatus() }
    }
}

private struct PermissionRow: View {
    let icon: String
    let title: String
    let rationale: String
    let granted: Bool
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .frame(width: 32, height: 32)
                .foregroundStyle(granted ? .green : .accentColor)

            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(rationale)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            if granted {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .font(.title3)
            } else {
                Button("授权", action: action)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
        .padding()
        .background(.thinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

#Preview {
    PermissionsView(onComplete: {})
}
