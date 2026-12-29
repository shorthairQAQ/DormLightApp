import Foundation
import CoreBluetooth
import SwiftUI
import UIKit

enum BLEConnectionStatus: Equatable {
    case poweredOff
    case unauthorized
    case scanning
    case connecting
    case connected
    case disconnected

    var label: String {
        switch self {
        case .poweredOff:   return "请打开蓝牙"
        case .unauthorized: return "未授权蓝牙"
        case .scanning:     return "正在搜寻床上灯…"
        case .connecting:   return "正在连接…"
        case .connected:    return "蓝牙直连"
        case .disconnected: return "未连接 · 点此重连"
        }
    }

    var dotColor: Color {
        switch self {
        case .connected:              return Color(red: 0.22, green: 0.85, blue: 0.56)
        case .scanning, .connecting:  return Color(red: 0.98, green: 0.72, blue: 0.22)
        default:                      return Color(red: 0.95, green: 0.36, blue: 0.36)
        }
    }
}

@MainActor
final class BLEManager: NSObject, ObservableObject {
    // 固件 UUID (与 DormLight.ino 严格一致)
    static let serviceUUID   = CBUUID(string: "7a6f0001-9c4b-4f82-8e1a-3d9b5c7e0100")
    static let cmdCharUUID   = CBUUID(string: "7a6f0002-9c4b-4f82-8e1a-3d9b5c7e0100")
    static let stateCharUUID = CBUUID(string: "7a6f0003-9c4b-4f82-8e1a-3d9b5c7e0100")

    @Published var connectionStatus: BLEConnectionStatus = .scanning
    @Published var state = DormLightState()
    @Published var toastMessage: String?

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var cmdChar: CBCharacteristic?
    private var stateChar: CBCharacteristic?

    // 分包接收缓冲（兼容任意 iOS BLE MTU，永不截断 JSON）
    private var rxBuffer = Data()

    // 实时拖动节流与防回弹锁
    private var lastLiveSendTime: TimeInterval = 0
    private var dragLockUntil: Date = .distantPast
    private var reconnectTask: Task<Void, Never>?
    private var fallbackScanTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: nil)
    }

    // MARK: - 扫描与重连

    func startScan() {
        guard central.state == .poweredOn else {
            updateStatusForCentralState(central.state)
            return
        }
        if let p = peripheral, p.state == .connected {
            connectionStatus = .connected
            return
        }
        fallbackScanTask?.cancel()
        connectionStatus = .scanning
        // 优先按 Service UUID 精准扫描
        central.scanForPeripherals(
            withServices: [Self.serviceUUID],
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
        // 若 4 秒未发现，自动切换名称兜底扫描（兼容所有广播包格式）
        fallbackScanTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled, let self = self, self.connectionStatus == .scanning else { return }
            self.central.stopScan()
            self.central.scanForPeripherals(
                withServices: nil,
                options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
            )
        }
    }

    func reconnect() {
        reconnectTask?.cancel()
        fallbackScanTask?.cancel()
        if let p = peripheral {
            central.cancelPeripheralConnection(p)
        }
        peripheral = nil
        cmdChar = nil
        stateChar = nil
        rxBuffer.removeAll()
        startScan()
    }

    func handleSceneActive() {
        if connectionStatus != .connected {
            startScan()
        } else {
            syncClockSilent()
            requestStatus()
        }
    }

    // MARK: - 指令发送底层

    func markUserDragging(duration: TimeInterval = 0.45) {
        dragLockUntil = Date().addingTimeInterval(duration)
    }

    func sendCommand(_ payload: [String: Any], live: Bool = false) {
        var dict = payload
        if live {
            dict["live"] = 1
            let now = Date().timeIntervalSince1970
            if now - lastLiveSendTime < 0.042 { return } // ~24Hz 丝滑节流
            lastLiveSendTime = now
            markUserDragging(duration: 0.45)
        } else {
            dict["live"] = 0
        }

        guard let p = peripheral, p.state == .connected, let ch = cmdChar else {
            return
        }
        guard let data = try? JSONSerialization.data(withJSONObject: dict, options: []) else {
            return
        }
        let writeType: CBCharacteristicWriteType = ch.properties.contains(.writeWithoutResponse)
            ? .withoutResponse
            : .withResponse
        p.writeValue(data, for: ch, type: writeType)
    }

    // MARK: - 高层语义控制方法 (单一全局亮度架构)

    func requestStatus() {
        sendCommand(["cmd": "status"])
    }

    func togglePower() {
        haptic(.medium)
        let targetOn = !state.isOn
        state.mode = targetOn ? (state.lastMode == "off" ? "study" : state.lastMode) : "off"
        sendCommand(["cmd": "power", "on": targetOn])
    }

    func setPower(_ on: Bool) {
        haptic(.medium)
        state.mode = on ? (state.lastMode == "off" ? "study" : state.lastMode) : "off"
        sendCommand(["cmd": "power", "on": on])
    }

    /// 唯一全局亮度总控（所有模式共用，关灯状态下拖动会自动唤醒）
    func setGlobalBrightness(_ bri: Int, live: Bool) {
        let clamped = max(4, min(255, bri))
        state.bri = clamped
        state.studyBright = clamped
        state.customBright = clamped
        state.gradBright = clamped
        state.ambientBright = clamped
        if state.mode == "night" {
            state.nightBright = clamped
        }
        if !state.isOn {
            state.mode = state.lastMode == "off" ? "study" : state.lastMode
        }
        sendCommand(["cmd": "bri", "val": clamped, "wake": true], live: live)
    }

    func setStudy(kelvin: Int, zone: Int? = nil, bri: Int? = nil, live: Bool = false) {
        let k = max(2700, min(6500, kelvin))
        state.studyKelvin = k
        if let z = zone { state.studyZone = z }
        if let b = bri { state.bri = max(4, min(255, b)) }
        state.mode = "study"
        state.lastMode = "study"

        var payload: [String: Any] = ["cmd": "study", "kelvin": k, "zone": state.studyZone]
        if let b = bri { payload["bri"] = max(4, min(255, b)) }
        sendCommand(payload, live: live)
    }

    func setCustomColor(r: Int, g: Int, b: Int, zone: Int? = nil, bri: Int? = nil, live: Bool = false) {
        state.customR = max(0, min(255, r))
        state.customG = max(0, min(255, g))
        state.customB = max(0, min(255, b))
        if let z = zone { state.customZone = z }
        if let br = bri { state.bri = max(4, min(255, br)) }
        state.mode = "custom"
        state.lastMode = "custom"

        var payload: [String: Any] = [
            "cmd": "custom",
            "r": state.customR, "g": state.customG, "b": state.customB,
            "zone": state.customZone
        ]
        if let br = bri { payload["bri"] = max(4, min(255, br)) }
        sendCommand(payload, live: live)
    }

    func setDualZone(wall: (Int, Int, Int), desk: (Int, Int, Int), live: Bool = false) {
        state.wall = [wall.0, wall.1, wall.2, 255]
        state.desk = [desk.0, desk.1, desk.2, 255]
        state.mode = "dual"
        state.lastMode = "dual"
        sendCommand([
            "cmd": "dual",
            "wall": state.wall,
            "desk": state.desk
        ], live: live)
    }

    func setGradient(c1: (Int, Int, Int), c2: (Int, Int, Int), speed: Int, bri: Int? = nil, live: Bool = false) {
        state.grad1 = [c1.0, c1.1, c1.2]
        state.grad2 = [c2.0, c2.1, c2.2]
        state.gradSpeed = max(0, min(100, speed))
        if let b = bri { state.bri = max(4, min(255, b)) }
        state.mode = "gradient"
        state.lastMode = "gradient"

        var payload: [String: Any] = [
            "cmd": "gradient",
            "c1": state.grad1,
            "c2": state.grad2,
            "speed": state.gradSpeed
        ]
        if let b = bri { payload["bri"] = max(4, min(255, b)) }
        sendCommand(payload, live: live)
    }

    func setNight(bri: Int = 18) {
        haptic(.light)
        let clamped = max(4, min(80, bri))
        state.nightBright = clamped
        state.bri = clamped
        state.mode = "night"
        state.lastMode = "night"
        sendCommand(["cmd": "night", "bri": clamped])
    }

    func setAmbient(fx: Int, speed: Int? = nil, live: Bool = false) {
        state.ambientFx = max(0, min(4, fx))
        if let s = speed { state.ambientSpeed = max(5, min(100, s)) }
        state.mode = "ambient"
        state.lastMode = "ambient"
        sendCommand([
            "cmd": "ambient",
            "fx": state.ambientFx,
            "speed": state.ambientSpeed
        ], live: live)
    }

    func setSleepTimer(minutes: Int, fade: Bool = true) {
        haptic(.light)
        state.timerSec = minutes > 0 ? minutes * 60 : 0
        sendCommand(["cmd": "timer", "min": minutes, "fade": fade])
        showToast(minutes > 0 ? "已设 \(minutes) 分钟后渐暗关灯" : "已取消定时关灯")
    }

    func saveAlarm(on: Bool, hour: Int, minute: Int, days: Int, repeatOn: Bool, leadMin: Int, holdMin: Int, zone: Int) {
        state.alarmOn = on
        state.alarmTime = String(format: "%02d:%02d", hour, minute)
        state.alarmDays = days
        state.alarmRepeat = repeatOn
        state.leadMin = leadMin
        state.holdMin = holdMin
        state.sunriseZone = zone

        sendCommand([
            "cmd": "alarm",
            "on": on,
            "h": hour,
            "m": minute,
            "days": days,
            "repeat": repeatOn,
            "lead": leadMin,
            "hold": holdMin,
            "zone": zone
        ])
    }

    func previewSunrise() {
        haptic(.medium)
        state.mode = "preview"
        sendCommand(["cmd": "mode", "set": "preview"])
        showToast("正在播放 15 秒日出预览")
    }

    func syncClockSilent(showNotice: Bool = false) {
        let epoch = Int(Date().timeIntervalSince1970)
        sendCommand(["cmd": "time", "epoch": epoch])
        if showNotice {
            haptic(.light)
            showToast("已同步当前手机时间到灯带时钟")
        }
    }

    /// L 型转角局部熄灯配置（支持边拖边在床上看实时黑口）
    func setCornerMask(on: Bool, start: Int, end: Int, preview: Bool = true, live: Bool = false) {
        let lo = max(0, min(state.numLeds - 1, min(start, end)))
        let hi = max(0, min(state.numLeds - 1, max(start, end)))
        state.maskOn = on
        state.maskStart = lo
        state.maskEnd = hi
        sendCommand([
            "cmd": "config",
            "maskOn": on,
            "maskStart": lo,
            "maskEnd": hi,
            "maskPreview": preview
        ], live: live)
    }

    func setSplitConfig(split: Int, swap: Bool, preview: Bool = true, live: Bool = false) {
        let s = max(1, min(state.numLeds - 1, split))
        state.splitIdx = s
        state.swapZone = swap
        sendCommand([
            "cmd": "config",
            "split": s,
            "swap": swap,
            "preview": preview
        ], live: live)
    }

    func setMaxMa(_ ma: Int) {
        haptic(.light)
        state.maxMa = ma
        sendCommand(["cmd": "config", "maxMa": ma])
        let amp = String(format: "%.1fA", Double(ma) / 1000.0)
        showToast("最大功率已切换至 \(amp)")
    }

    func setWifiEnabled(_ on: Bool) {
        state.wifiOn = on
        sendCommand(["cmd": "config", "wifi": on])
        showToast(on ? "已开启 DormLight Wi-Fi 热点" : "已关闭 Wi-Fi（长按板子 BOOT 键 4 秒可恢复）")
    }

    // MARK: - 触觉反馈与轻提示

    func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        let gen = UIImpactFeedbackGenerator(style: style)
        gen.impactOccurred()
    }

    func showToast(_ message: String) {
        toastTask?.cancel()
        withAnimation(.easeOut(duration: 0.2)) {
            toastMessage = message
        }
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard !Task.isCancelled, let self = self else { return }
            withAnimation(.easeIn(duration: 0.25)) {
                self.toastMessage = nil
            }
        }
    }

    // MARK: - 内部状态同步处理

    private func updateStatusForCentralState(_ state: CBManagerState) {
        switch state {
        case .poweredOn:
            startScan()
        case .poweredOff:
            connectionStatus = .poweredOff
        case .unauthorized:
            connectionStatus = .unauthorized
        default:
            connectionStatus = .disconnected
        }
    }

    private func handleIncomingData(_ chunk: Data) {
        rxBuffer.append(chunk)

        // 按换行符拆包（兼容 v2.1 分包推送 + v2.0 单包无换行 JSON）
        if let newlineRange = rxBuffer.firstRange(of: Data([0x0A])) {
            let line = rxBuffer.subdata(in: 0..<newlineRange.lowerBound)
            rxBuffer.removeSubrange(0..<newlineRange.upperBound)
            decodeStatusPacket(line)
            // 如果缓冲里还有完整包，递归处理
            if rxBuffer.contains(0x0A) {
                handleIncomingData(Data())
            }
        } else if rxBuffer.last == 0x7D { // '}' 兼容未升级 v2.0 固件单包推送
            let candidate = rxBuffer
            if let decoded = try? JSONDecoder().decode(DormLightState.self, from: candidate) {
                rxBuffer.removeAll()
                applyDecodedState(decoded)
            }
        }

        // 防御极端异常数据无限堆积
        if rxBuffer.count > 4096 {
            rxBuffer.removeAll()
        }
    }

    private func decodeStatusPacket(_ data: Data) {
        guard !data.isEmpty else { return }
        guard let decoded = try? JSONDecoder().decode(DormLightState.self, from: data) else {
            return
        }
        applyDecodedState(decoded)
    }

    private func applyDecodedState(_ decoded: DormLightState) {
        // 用户正在手指拖动滑块时，不覆盖正在拖动的值，彻底消除回弹跳动
        if Date() < dragLockUntil {
            state.time = decoded.time
            state.date = decoded.date
            state.timerSec = decoded.timerSec
            state.ver = decoded.ver
            return
        }
        state = decoded
    }

    private func scheduleReconnect() {
        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled, let self = self else { return }
            self.startScan()
        }
    }
}

// MARK: - CoreBluetooth 回调 (安全桥接到 MainActor)

extension BLEManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let cbState = central.state
        Task { @MainActor in
            self.updateStatusForCentralState(cbState)
        }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let localName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name ?? ""
        let advUUIDs = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let matches = advUUIDs.contains(Self.serviceUUID) || localName == "DormLight"
        guard matches else { return }

        Task { @MainActor in
            self.fallbackScanTask?.cancel()
            self.central.stopScan()
            self.peripheral = peripheral
            peripheral.delegate = self
            self.connectionStatus = .connecting
            self.central.connect(peripheral, options: nil)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            self.rxBuffer.removeAll()
            peripheral.discoverServices([Self.serviceUUID])
        }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didFailToConnect peripheral: CBPeripheral,
        error: Error?
    ) {
        Task { @MainActor in
            self.connectionStatus = .disconnected
            self.scheduleReconnect()
        }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didDisconnectPeripheral peripheral: CBPeripheral,
        error: Error?
    ) {
        Task { @MainActor in
            self.cmdChar = nil
            self.stateChar = nil
            self.rxBuffer.removeAll()
            self.connectionStatus = .disconnected
            self.scheduleReconnect()
        }
    }
}

extension BLEManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let services = peripheral.services else { return }
        for svc in services where svc.uuid == Self.serviceUUID {
            peripheral.discoverCharacteristics([Self.cmdCharUUID, Self.stateCharUUID], for: svc)
        }
    }

    nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        guard error == nil, let chars = service.characteristics else { return }
        Task { @MainActor in
            for ch in chars {
                if ch.uuid == Self.cmdCharUUID {
                    self.cmdChar = ch
                } else if ch.uuid == Self.stateCharUUID {
                    self.stateChar = ch
                    peripheral.setNotifyValue(true, for: ch)
                }
            }
            if self.cmdChar != nil && self.stateChar != nil {
                self.connectionStatus = .connected
                self.haptic(.light)
                // 连接成功：静默自动校时 + 主动拉取最新完整状态
                Task { [weak self] in
                    try? await Task.sleep(nanoseconds: 150_000_000)
                    guard let self = self else { return }
                    self.syncClockSilent(showNotice: false)
                    self.requestStatus()
                }
            }
        }
    }

    nonisolated func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard error == nil, characteristic.uuid == Self.stateCharUUID, let data = characteristic.value else {
            return
        }
        Task { @MainActor in
            self.handleIncomingData(data)
        }
    }
}
