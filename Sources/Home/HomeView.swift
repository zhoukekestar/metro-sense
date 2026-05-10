import SwiftUI

/// Placeholder shown in calibrating + working states.
/// Phase 0 only renders a status card; richer trip history / feedback UI lands
/// in Phase 5–6.
struct HomeView: View {
    @Environment(AppState.self) private var appState
    @State private var showingSensorDashboard = false

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            statusBadge
                .padding(.bottom, 8)

            Text(headline)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            Text(subhead)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Button {
                showingSensorDashboard = true
            } label: {
                Label("查看采集数据", systemImage: "chart.xyaxis.line")
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)

            Spacer()

            Text("到站时会自动通知你")
                .font(.footnote)
                .foregroundStyle(.tertiary)
                .padding(.bottom, 32)
        }
        .sheet(isPresented: $showingSensorDashboard) {
            SensorDashboardView()
        }
    }

    private var statusBadge: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(badgeColor)
                .frame(width: 8, height: 8)
            Text(badgeLabel)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.thinMaterial, in: Capsule())
    }

    private var badgeLabel: String {
        switch appState.phase {
        case .calibrating: "校准中"
        case .working: "工作中"
        default: ""
        }
    }

    private var badgeColor: Color {
        switch appState.phase {
        case .calibrating: .orange
        case .working: .green
        default: .gray
        }
    }

    private var headline: String {
        switch appState.phase {
        case .calibrating: "已识别你的通勤模式"
        case .working: "通勤助手已就绪"
        default: ""
        }
    }

    private var subhead: String {
        switch appState.phase {
        case .calibrating:
            "前几次提醒可能不够准 — 点 \"对了 / 错了\" 帮我快速校准"
        case .working:
            "你不需要做任何操作 — 出门坐地铁,App 会在快到下车站时提醒你"
        default:
            ""
        }
    }
}

#Preview("Calibrating") {
    HomeView().environment(AppState.preview(phase: .calibrating))
}

#Preview("Working") {
    HomeView().environment(AppState.preview(phase: .working))
}
