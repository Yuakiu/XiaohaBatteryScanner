import SwiftUI

struct ContentView: View {
    @StateObject private var scanner = XiaohaScanner()

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    batteryCard
                    controlCard
                    bindCard
                    logCard
                }
                .padding()
            }
            .navigationTitle("小哈锂电扫描")
            .navigationBarTitleDisplayMode(.inline)
            .background(Color(.systemGroupedBackground))
        }
        .navigationViewStyle(.stack)
    }

    // MARK: - 电量卡片

    private var batteryCard: some View {
        VStack(spacing: 10) {
            if let r = scanner.reading {
                Text("\(r.percent)")
                    .font(.system(size: 96, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                Text("%")
                    .font(.title2)
                    .foregroundColor(.secondary)
                    .offset(y: -40)
                    .padding(.bottom, -40)
            } else {
                Text("--")
                    .font(.system(size: 96, weight: .heavy, design: .rounded))
                    .foregroundColor(.secondary)
            }

            if let r = scanner.reading {
                VStack(spacing: 4) {
                    Text(r.devicePrefix)
                        .font(.headline)
                    Text("RSSI \(r.rssi) dBm · \(Self.fmt(r.observedAt))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            } else {
                Text("等待接收小哈广播信号…")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    // MARK: - 控制卡片

    private var controlCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("扫描周期")
                Spacer()
                Stepper(
                    value: $scanner.intervalSec,
                    in: 15...60,
                    step: 5
                ) {
                    Text("\(Int(scanner.intervalSec)) 秒")
                        .monospacedDigit()
                        .foregroundColor(.primary)
                }
                .onChange(of: scanner.intervalSec) { newValue in
                    scanner.setInterval(newValue)
                }
            }

            HStack {
                Text("蓝牙状态")
                Spacer()
                Text(scanner.bluetoothStateText)
                    .foregroundColor(scanner.bluetoothStateText == "已开启" ? .green : .orange)
            }

            if !scanner.knownServiceUUIDs.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("已捕获广播服务 UUID（支持锁屏后台刷新）")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    ForEach(scanner.knownServiceUUIDs, id: \.self) { uuid in
                        Text(uuid)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }

            HStack(spacing: 12) {
                Button(action: {
                    scanner.isRunning ? scanner.stop() : scanner.start()
                }) {
                    Text(scanner.isRunning ? "停止扫描" : "开始扫描")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(scanner.isRunning ? .red : .blue)

                Button("立即扫一次") {
                    scanner.triggerNow()
                }
                .buttonStyle(.bordered)
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    // MARK: - 绑定卡片

    private var bindCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("绑定电池")
                .font(.headline)

            if let prefix = scanner.boundPrefix {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(prefix)
                            .font(.subheadline)
                        Text("已绑定（只读取该电池）")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button("解绑") { scanner.unbind() }
                        .buttonStyle(.bordered)
                }
            } else {
                Text("未绑定：自动匹配信号最强的小哈广播。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                if scanner.reading != nil {
                    Button("绑定当前设备") {
                        scanner.bindCurrent()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    // MARK: - 日志卡片

    private var logCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("日志")
                .font(.headline)
            Text(scanner.lastLog)
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private static func fmt(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: d)
    }
}
