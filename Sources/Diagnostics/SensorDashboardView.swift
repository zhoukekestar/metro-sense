import Charts
import Foundation
import SwiftData
import SwiftUI

struct SensorDashboardView: View {
    @Environment(AppState.self) private var appState
    @Environment(SensorCaptureCoordinator.self) private var sensorCapture
    @Environment(\.modelContext) private var modelContext

    @State private var motionSamples: [MotionSample] = []
    @State private var locationSamples: [LocationSample] = []
    @State private var diagnosticsSummary: SensorDataDiagnosticsSummary?
    @State private var refreshError: String?
    @State private var actionMessage: String?
    @State private var exportURL: URL?
    @State private var refreshedAt = Date()

    private let recentWindow: TimeInterval = 30
    private let refreshTimer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    actionBar
                    summaryGrid
                    motionSection
                    locationSection
                    storageSection

                    if let refreshError {
                        Text(refreshError)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .padding(.horizontal)
                    }
                    if let actionMessage {
                        Text(actionMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)
                    }
                }
                .padding(.vertical, 16)
            }
            .navigationTitle("采集数据")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: refresh) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("刷新")
                }
            }
        }
        .task {
            sensorCapture.refreshLearningProgress(appState: appState)
            refresh()
        }
        .onReceive(refreshTimer) { date in
            refreshedAt = date
            refresh()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(captureLabel, systemImage: captureIcon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(sensorCapture.captureState == .learning ? .green : .secondary)

            Text("刷新 \(refreshedAt.formatted(date: .omitted, time: .standard))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal)
    }

    private var actionBar: some View {
        HStack(spacing: 10) {
            if let exportURL {
                ShareLink(item: exportURL) {
                    Label("分享导出", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            } else {
                Button {
                    exportData()
                } label: {
                    Label("导出", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            Button {
                Task { await importSystemActivity() }
            } label: {
                Label("Activity", systemImage: "clock.arrow.circlepath")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button {
                seedMockData()
            } label: {
                Label("Mock", systemImage: "testtube.2")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal)
    }

    private var summaryGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            SummaryTile(
                title: "运动",
                value: "\(recentMotionSamples.count)",
                detail: "近 \(Int(recentWindow)) 秒 · |A| \(latestMotionMagnitude)",
                icon: "waveform.path.ecg"
            )
            SummaryTile(
                title: "位置",
                value: "\(recentLocationSamples.count)",
                detail: latestText(for: locationSamples.first?.timestamp),
                icon: "location"
            )
            SummaryTile(
                title: "落盘",
                value: formatBytes(diagnosticsSummary?.journalStorage.totalBytes ?? 0),
                detail: "总计 \(diagnosticsSummary?.counts.total ?? 0) 条",
                icon: "externaldrive"
            )
        }
        .padding(.horizontal)
    }

    private var motionSection: some View {
        SensorSection(title: "运动强度", subtitle: latestMotionSummary, icon: "figure.walk.motion") {
            if motionMagnitudePoints.isEmpty {
                EmptySensorState(text: "还没有 motion 样本")
            } else {
                Chart(motionMagnitudePoints) { point in
                    LineMark(
                        x: .value("时间", point.timestamp),
                        y: .value("|A|", point.value)
                    )
                    .foregroundStyle(.blue)
                    .lineStyle(.init(lineWidth: 1.8))
                }
                .chartLegend(.hidden)
                .frame(height: 140)
            }
        }
    }

    private var locationSection: some View {
        SensorSection(title: "最新位置", subtitle: latestLocationSummary, icon: "location") {
            if let sample = locationSamples.first {
                VStack(spacing: 8) {
                    DetailRow(
                        title: "坐标",
                        value: "\(format(sample.latitude, digits: 5)), \(format(sample.longitude, digits: 5))",
                        detail: "来源 \(sample.sourceRaw)"
                    )
                    DetailRow(
                        title: "精度 / 速度",
                        value: "\(format(sample.horizontalAccuracy))m / \(format(max(sample.speed, 0)))m/s",
                        detail: "最近 \(recentLocationSamples.count) 条位置样本"
                    )
                }
            } else {
                EmptySensorState(text: "还没有 location 样本")
            }
        }
    }

    private var storageSection: some View {
        SensorSection(title: "存储落盘", subtitle: storageSubtitle, icon: "folder") {
            VStack(spacing: 8) {
                DetailRow(
                    title: "每日 JSONL",
                    value: formatBytes(diagnosticsSummary?.journalStorage.totalBytes ?? 0),
                    detail: diagnosticsSummary?.journalStorage.rootURL.lastPathComponent ?? "MetroSenseDebugData"
                )
                DetailRow(
                    title: "50Hz 日增估算",
                    value: formatBytes(diagnosticsSummary?.journalStorage.estimatedMotionBytesPerDayAt50Hz ?? 0),
                    detail: "全量明细在导出的 CSV/JSONL 里"
                )
                DetailRow(
                    title: "类型计数",
                    value: compactCounts,
                    detail: "不在实时页渲染明细,避免卡顿"
                )
            }
        }
    }

    private var captureLabel: String {
        switch sensorCapture.captureState {
        case .learning:
            "实时采集中"
        case .stopped:
            "采集未启动"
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

    private var recentMotionSamples: [MotionSample] {
        samples(motionSamples, date: \.timestamp)
    }

    private var recentLocationSamples: [LocationSample] {
        samples(locationSamples, date: \.timestamp)
    }

    private var chartMotionSamples: [MotionSample] {
        downsample(Array(recentMotionSamples.reversed()), maxCount: 120)
    }

    private var motionMagnitudePoints: [SeriesPoint] {
        chartMotionSamples.map { sample in
            SeriesPoint(
                timestamp: sample.timestamp,
                value: sqrt(sample.accX * sample.accX + sample.accY * sample.accY + sample.accZ * sample.accZ)
            )
        }
    }

    private var latestMotionSummary: String {
        guard let sample = motionSamples.first else { return "等待样本" }
        return "|A| \(motionMagnitude(sample)) · X \(format(sample.accX)) · Y \(format(sample.accY)) · Z \(format(sample.accZ))"
    }

    private var latestMotionMagnitude: String {
        guard let sample = motionSamples.first else { return "--" }
        return motionMagnitude(sample)
    }

    private var latestLocationSummary: String {
        guard let sample = locationSamples.first else { return "等待样本" }
        return "\(format(sample.latitude, digits: 5)), \(format(sample.longitude, digits: 5)) · 精度 \(format(sample.horizontalAccuracy))m"
    }

    private var storageSubtitle: String {
        guard let diagnosticsSummary else { return "等待统计" }
        return "\(diagnosticsSummary.counts.total) 条 · \(formatBytes(diagnosticsSummary.totalEstimatedBytes))"
    }

    private var compactCounts: String {
        guard let counts = diagnosticsSummary?.counts else { return "0" }
        return "M \(counts.motion) / L \(counts.location) / A \(counts.altitude) / Act \(counts.activity)"
    }

    private func refresh() {
        do {
            motionSamples = try fetch(MotionSample.self, sort: \.timestamp, limit: 1_500)
            locationSamples = try fetch(LocationSample.self, sort: \.timestamp, limit: 120)
            diagnosticsSummary = try SensorDataDiagnostics.summarize(context: modelContext)
            refreshError = nil
        } catch {
            refreshError = "刷新失败: \(error.localizedDescription)"
            AppLogger.shared.log("Sensor dashboard refresh failed: \(error)", category: .sensor, level: .error)
        }
    }

    private func fetch<T: PersistentModel>(_ type: T.Type, sort keyPath: KeyPath<T, Date>, limit: Int) throws -> [T] {
        var descriptor = FetchDescriptor<T>(sortBy: [SortDescriptor(keyPath, order: .reverse)])
        descriptor.fetchLimit = limit
        return try modelContext.fetch(descriptor)
    }

    private func samples<T>(_ values: [T], date keyPath: KeyPath<T, Date>) -> [T] {
        let cutoff = refreshedAt.addingTimeInterval(-recentWindow)
        return values.filter { $0[keyPath: keyPath] >= cutoff }
    }

    private func downsample<T>(_ values: [T], maxCount: Int) -> [T] {
        guard values.count > maxCount else { return values }
        let stride = Int(ceil(Double(values.count) / Double(maxCount)))
        return values.enumerated().compactMap { index, value in
            index.isMultiple(of: stride) ? value : nil
        }
    }

    private func latestText(for date: Date?) -> String {
        guard let date else { return "无" }
        return date.formatted(date: .omitted, time: .standard)
    }

    private func motionMagnitude(_ sample: MotionSample) -> String {
        format(sqrt(sample.accX * sample.accX + sample.accY * sample.accY + sample.accZ * sample.accZ))
    }

    private func format(_ value: Double, digits: Int = 2) -> String {
        String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    private func importSystemActivity() async {
        let result = await sensorCapture.importRecentSystemActivity(days: 7)
        actionMessage = result.message
        sensorCapture.refreshLearningProgress(appState: appState)
        refresh()
    }

    private func exportData() {
        do {
            sensorCapture.flush()
            try modelContext.save()
            exportURL = try SensorDataExporter.exportAll(from: modelContext)
            actionMessage = "已导出 \(exportURL?.lastPathComponent ?? "all_sensor_events.csv")"
            refresh()
        } catch {
            actionMessage = "导出失败: \(error.localizedDescription)"
        }
    }

    private func seedMockData() {
        do {
            let result = try sensorCapture.seedMockData(days: 7)
            sensorCapture.refreshLearningProgress(appState: appState)
            actionMessage = "已写入 Mock: \(result.days) 天, motion \(result.motionSamples), location \(result.locationSamples)"
            refresh()
        } catch {
            actionMessage = "Mock 写入失败: \(error.localizedDescription)"
        }
    }
}

private struct SeriesPoint: Identifiable {
    let id = UUID()
    let timestamp: Date
    let value: Double
}

private struct SummaryTile: View {
    let title: String
    let value: String
    let detail: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(.tint)
                Spacer()
                Text(value)
                    .font(.title3.bold())
                    .monospacedDigit()
            }

            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Text(detail)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .monospacedDigit()
        }
        .padding(12)
        .background(.thinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct SensorSection<Content: View>: View {
    let title: String
    let subtitle: String
    let icon: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: icon)
                    .foregroundStyle(.tint)
                    .frame(width: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }

            content
        }
        .padding(14)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal)
    }
}

private struct DetailRow: View {
    let title: String
    let value: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                Spacer()
                Text(value)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .monospacedDigit()
            }

            Text(detail)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .monospacedDigit()
        }
        .padding(.vertical, 4)
    }
}

private struct EmptySensorState: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 80)
            .background(.quaternary.opacity(0.4))
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

#Preview {
    let container = AppModelContainer.make(inMemory: true)
    SensorDashboardView()
        .modelContainer(container)
        .environment(AppState.preview(phase: .learning))
        .environment(SensorCaptureCoordinator(modelContext: container.mainContext))
}
