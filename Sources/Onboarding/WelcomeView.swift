import SwiftUI

struct WelcomeView: View {
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            Image(systemName: "tram.fill")
                .font(.system(size: 80, weight: .light))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)

            VStack(spacing: 12) {
                Text("MetroSense")
                    .font(.largeTitle.bold())

                Text("不用选车站,不用按开始")
                    .font(.title3)
                    .foregroundStyle(.secondary)

                Text("让 AI 自动学习你的通勤,在快到下车站时提醒你")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()

            VStack(spacing: 8) {
                Button(action: onContinue) {
                    Text("开始")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Text("所有数据只在本机处理,不会上传")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
    }
}

#Preview {
    WelcomeView(onContinue: {})
}
