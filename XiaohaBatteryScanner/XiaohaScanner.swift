import Foundation
import CoreBluetooth

/// 独立的小哈锂电 BLE 广播扫描器（无需与车机连接，被动解析广播名中的 SOC 电量）。
///
/// 行为与原 NinebotDash 一致：
/// - 周期可调（15~60 秒，默认 20 秒）
/// - 每轮只开 4 秒「突发扫描窗口」，避免长时间占用 2.4GHz 干扰其它蓝牙/Wi-Fi
/// - 命中已绑定电池即提前关闭窗口
/// - 捕获小哈广播的 Service UUID，用于 iOS 后台带过滤扫描（锁屏持续刷新）
final class XiaohaScanner: NSObject, ObservableObject {

    // MARK: - Published UI state

    @Published private(set) var reading: XiaohaBatteryReading?
    @Published private(set) var isRunning = false
    @Published private(set) var bluetoothStateText = "未知"
    @Published private(set) var boundPrefix: String?
    @Published private(set) var boundDeviceID: String?
    @Published private(set) var knownServiceUUIDs: [String] = []
    @Published var intervalSec: Double = 20.0
    @Published private(set) var lastLog = "尚未开始扫描"

    // MARK: - Internal

    private var central: CBCentralManager!
    private let queue = DispatchQueue(label: "xiaoha.scanner", qos: .userInitiated)
    private var cycleTimer: DispatchSourceTimer?
    private var windowStopWork: DispatchWorkItem?
    private var windowActive = false
    private var bestInWindow: XiaohaBatteryReading?
    private var windowPublishedCurrentPrefix = false
    private var seenServiceUUIDs: [CBUUID] = []
    private var lastPublishedPrefix: String?
    private var lastPublishedRssi = Int.min
    private var lastPublishedUptime: TimeInterval = 0

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: queue)
    }

    // MARK: - Public API

    func start() {
        queue.async { [weak self] in
            guard let self else { return }
            guard self.central.state == .poweredOn else {
                self.postMain { $0.lastLog = "蓝牙未开启，请先在系统设置中打开蓝牙" }
                return
            }
            self.isRunningOnMain(true)
            self.rebuildCycleTimer(fireImmediately: true)
            self.postLog("开始周期扫描（每 \(Int(self.intervalSec)) 秒）")
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.cycleTimer?.cancel()
            self.cycleTimer = nil
            self.endWindow()
            self.syncUnderlyingScan()
            self.isRunningOnMain(false)
            self.postLog("已停止扫描")
        }
    }

    func triggerNow() {
        queue.async { [weak self] in
            guard let self, self.central.state == .poweredOn else { return }
            self.beginWindow()
        }
    }

    func setInterval(_ sec: Double) {
        let clamped = min(max(sec.rounded(), 15.0), 60.0)
        queue.async { [weak self] in
            guard let self else { return }
            self.intervalSec = clamped
            if self.isRunning {
                self.rebuildCycleTimer(fireImmediately: false)
            }
        }
    }

    func bindCurrent() {
        queue.async { [weak self] in
            guard let self, let r = self.reading else { return }
            self.boundPrefix = r.devicePrefix
            self.boundDeviceID = r.deviceID
            self.postMain {
                $0.boundPrefix = r.devicePrefix
                $0.boundDeviceID = r.deviceID
            }
            self.postLog("已绑定：\(r.devicePrefix)（当前 \(r.percent)%）")
        }
    }

    func unbind() {
        queue.async { [weak self] in
            guard let self else { return }
            self.boundPrefix = nil
            self.boundDeviceID = nil
            self.postMain {
                $0.boundPrefix = nil
                $0.boundDeviceID = nil
            }
            self.postLog("已解除绑定，切换为自动匹配信号最强的小哈广播")
        }
    }

    // MARK: - Scan window & cycle timer

    private func rebuildCycleTimer(fireImmediately: Bool) {
        cycleTimer?.cancel()
        cycleTimer = nil
        let interval = intervalSec
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(
            deadline: fireImmediately ? .now() : .now() + interval,
            repeating: interval,
            leeway: .seconds(1)
        )
        timer.setEventHandler { [weak self] in
            self?.beginWindow()
        }
        cycleTimer = timer
        timer.resume()
    }

    private func beginWindow() {
        guard central.state == .poweredOn else { return }
        windowStopWork?.cancel()
        bestInWindow = nil
        windowPublishedCurrentPrefix = false
        windowActive = true
        syncUnderlyingScan()

        let stop = DispatchWorkItem { [weak self] in
            self?.endWindow()
        }
        windowStopWork = stop
        queue.asyncAfter(deadline: .now() + 4.0, execute: stop)
    }

    private func endWindow() {
        windowStopWork?.cancel()
        windowStopWork = nil
        let wasActive = windowActive
        let best = bestInWindow
        let publishedCurrent = windowPublishedCurrentPrefix
        windowActive = false
        bestInWindow = nil
        windowPublishedCurrentPrefix = false

        let hasExplicitBind = (boundPrefix?.isEmpty == false) || (boundDeviceID?.isEmpty == false)
        if wasActive && !hasExplicitBind && !publishedCurrent, let candidate = best {
            if shouldAcceptUnboundCandidate(candidate, now: ProcessInfo.processInfo.systemUptime) {
                publish(candidate)
            }
        }
        syncUnderlyingScan()
    }

    private func syncUnderlyingScan() {
        guard central.state == .poweredOn else { return }
        if windowActive {
            let filter: [CBUUID]? = seenServiceUUIDs.isEmpty ? nil : seenServiceUUIDs
            central.scanForPeripherals(
                withServices: filter,
                options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
            )
        } else {
            if central.isScanning { central.stopScan() }
        }
    }

    // MARK: - Candidate selection (防止误读旁边车主的小哈)

    private func shouldAcceptUnboundCandidate(_ candidate: XiaohaBatteryReading, now: TimeInterval) -> Bool {
        guard let currentPrefix = lastPublishedPrefix else { return true }
        if candidate.devicePrefix == currentPrefix { return true }
        guard candidate.rssi >= -72 else { return false }
        let oldMissingLongEnough = (now - lastPublishedUptime) > 60.0
        let clearlyCloser = candidate.rssi >= (lastPublishedRssi + 8)
        return oldMissingLongEnough || clearlyCloser
    }

    private func publish(_ reading: XiaohaBatteryReading) {
        lastPublishedPrefix = reading.devicePrefix
        lastPublishedRssi = reading.rssi
        lastPublishedUptime = reading.observedUptime
        postMain { $0.reading = reading }
    }

    // MARK: - Main-thread helpers

    private func postMain(_ body: @escaping (XiaohaScanner) -> Void) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            body(self)
        }
    }

    private func isRunningOnMain(_ v: Bool) {
        postMain { $0.isRunning = v }
    }

    private func postLog(_ msg: String) {
        postMain { $0.lastLog = "[\(Self.timeString())] \(msg)" }
    }

    private static func timeString() -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: Date())
    }
}

// MARK: - CBCentralManagerDelegate

extension XiaohaScanner: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let text: String
        switch central.state {
        case .poweredOn: text = "已开启"
        case .poweredOff: text = "已关闭"
        case .unauthorized: text = "未授权（请在设置中允许蓝牙）"
        case .unsupported: text = "设备不支持"
        case .resetting: text = "重置中"
        default: text = "未知"
        }
        postMain { $0.bluetoothStateText = text }
        if central.state == .poweredOn {
            syncUnderlyingScan()
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let advName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let gapName = (peripheral.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmed = advName.isEmpty ? gapName : advName

        var uuids: [CBUUID] = []
        if let list = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] {
            uuids.append(contentsOf: list)
        }
        if let list = advertisementData[CBAdvertisementDataOverflowServiceUUIDsKey] as? [CBUUID] {
            uuids.append(contentsOf: list)
        }
        if let sd = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data] {
            uuids.append(contentsOf: sd.keys)
        }

        guard let xh = XiaohaAdvertisementParser.parse(
            name: trimmed,
            deviceID: peripheral.identifier.uuidString,
            rssi: RSSI.intValue,
            advertisedServiceUUIDs: uuids.map(\.uuidString)
        ) else { return }

        // 捕获 Service UUID 供后台过滤扫描
        let hadUUIDs = !seenServiceUUIDs.isEmpty
        for u in uuids where !seenServiceUUIDs.contains(u) {
            seenServiceUUIDs.append(u)
        }
        if !seenServiceUUIDs.isEmpty && !hadUUIDs {
            postMain { $0.knownServiceUUIDs = self.seenServiceUUIDs.map(\.uuidString) }
        }

        guard XiaohaAdvertisementParser.matchesBinding(
            xh, boundPrefix: boundPrefix, boundDeviceID: boundDeviceID
        ) else { return }

        let hasExplicitBind = (boundPrefix?.isEmpty == false) || (boundDeviceID?.isEmpty == false)
        if hasExplicitBind {
            publish(xh)
            if windowActive { endWindow() }
        } else if let curPrefix = lastPublishedPrefix, xh.devicePrefix == curPrefix {
            windowPublishedCurrentPrefix = true
            publish(xh)
        } else {
            if bestInWindow == nil || xh.rssi > (bestInWindow?.rssi ?? Int.min) {
                bestInWindow = xh
            }
            if !windowActive && shouldAcceptUnboundCandidate(xh, now: xh.observedUptime) {
                publish(xh)
            }
        }
    }
}
