import SwiftUI
import SwiftData

struct LearningStatusView: View {
    @Environment(AppState.self) private var appState
    @Environment(SensorCaptureCoordinator.self) private var sensorCapture
    @Environment(\.modelContext) private var modelContext
    @State private var exportURL: URL?
    @State private var exportError: String?
    @State private var showingSensorDashboard = false

    var body: some View {
        VStack(spacing: 28) {
            Spacer()

            Image(systemName: "brain.head.profile")
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(.tint)
                .symbolEffect(.pulse)

            VStack(spacing: 12) {
                Text("AI 正在学习你的通勤习惯")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)

                Text("预计 3 个工作日后开始自动提醒")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal)

            VStack(spacing: 8) {
                ProgressView(value: appState.learningProgress)
                    .progressViewStyle(.linear)
                Text("已采集 \(appState.validCommuteSamples) / \(AppState.learningSampleTarget) 次有效通勤")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 40)

            VStack(spacing: 12) {
                Label(captureLabel, systemImage: captureIcon)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(sensorCapture.captureState == .learning ? .green : .secondary)

                exportControl

                Button {
                    showingSensorDashboard = true
                } label: {
                    Label("查看实时数据", systemImage: "chart.xyaxis.line")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }
            .padding(.horizontal)

            Spacer()

            Text("无需任何操作,正常使用手机就好")
                .font(.footnote)
                .foregroundStyle(.tertiary)
                .padding(.bottom, 32)
        }
        .sheet(isPresented: $showingSensorDashboard) {
            SensorDashboardView()
        }
        .task {
            sensorCapture.refreshLearningProgress(appState: appState)
        }
    }

    private var exportControl: some View {
        VStack(spacing: 8) {
            if let exportURL {
                ShareLink(item: exportURL) {
                    Label("分享 CSV", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)

                Text(exportURL.lastPathComponent)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            } else {
                Button(action: exportData) {
                    Label("导出原始数据", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }

            if let exportError {
                Text(exportError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var captureLabel: String {
        switch sensorCapture.captureState {
        case .learning:
            "正在采集位置、运动与气压"
        case .stopped:
            "等待授权后开始采集"
        }
    }

    private var captureIcon: String {
        switch sensorCapture.captureState {
        case .learning:
            "dot.radiowaves.left.and.right"
        case .stopped:
            "pause.circle"
        }
    }

    private func exportData() {
        do {
            sensorCapture.flush()
            try modelContext.save()
            exportURL = try SensorDataExporter.exportAll(from: modelContext)
            exportError = nil
        } catch {
            exportError = "导出失败:\(error.localizedDescription)"
            AppLogger.shared.log("Sensor export failed: \(error)", category: .sensor, level: .error)
        }
    }
}

#Preview {
    let container = AppModelContainer.make(inMemory: true)
    LearningStatusView()
        .modelContainer(container)
        .environment(AppState.preview(phase: .learning))
        .environment(SensorCaptureCoordinator(modelContext: container.mainContext))
}
