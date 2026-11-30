import Foundation

/// Parsed Xiaoha lithium battery BLE broadcast sample (e.g. `HBB1000000001SOC046`).
/// 提取自 NinebotDash 开源项目（MIT）。
public struct XiaohaBatteryReading: Sendable, Equatable {
    public let percent: Int
    public let devicePrefix: String
    public let rawName: String
    public let deviceID: String
    public let rssi: Int
    public let advertisedServiceUUIDs: [String]
    public let observedAt: Date
    public let observedUptime: TimeInterval

    public init(
        percent: Int,
        devicePrefix: String,
        rawName: String,
        deviceID: String,
        rssi: Int,
        advertisedServiceUUIDs: [String] = [],
        observedAt: Date = Date(),
        observedUptime: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) {
        self.percent = min(max(percent, 0), 100)
        self.devicePrefix = devicePrefix
        self.rawName = rawName
        self.deviceID = deviceID
        self.rssi = rssi
        self.advertisedServiceUUIDs = advertisedServiceUUIDs
        self.observedAt = observedAt
        self.observedUptime = observedUptime
    }
}
