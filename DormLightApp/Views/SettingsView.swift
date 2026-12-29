import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var ble: BLEManager

    @State private var maskOn = false
    @State private var maskStart: Double = 110
    @State private var maskEnd: Double = 116
    @State private var splitIdx: Double = 114
    @State private var swapZone = false
    @State private var wifiOn = true
    @State private var isHydrating = false
    @State private var isDraggingMaskStart = false
    @State private var isDraggingMaskEnd = false
    @State private var isDraggingSplit = false

    private var maxLedIndex: Double {
        Double(max(1, ble.state.numLeds - 1))
    }

    private var maskedCount: Int {
        guard maskOn else { return 0 }
        let lo = Int(min(maskStart, maskEnd))
        let hi = Int(max(maskStart, maskEnd))
        return hi - lo + 1
    }

    var body: some View {
        ZStack {
            Color(red: 0.055, green: 0.062, blue: 0.086)
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("灯带设置")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(.white)
                            Text("转角防直射熄灯 · 长短边校准 · 供电保护")
                                .font(.system(size: 12))
                                .foregroundColor(.white.opacity(0.55))
                        }
                        Spacer()
                    }

                    cornerBlackoutCard
                    splitCalibrationCard
                    powerCapCard
                    systemInfoCard
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
        }
        .onAppear { syncFromBle() }
        .onChange(of: ble.state.maskOn) { _ in syncFromBle() }
        .onChange(of: ble.state.splitIdx) { _ in syncFromBle() }
        .onChange(of: ble.state.wifiOn) { newVal in wifiOn = newVal }
    }

    // MARK: - 1. L 型转角灯珠局部熄灯（防直射晃眼核心功能）

    private var cornerBlackoutCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Image(systemName: "eye.slash.fill")
                            .foregroundColor(.amberGlow)
                        Text("转角灯珠局部熄灯")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    Text("只给转角那几颗发送纯黑指令，后面的灯带照常供电发光")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.55))
                }
                Spacer()
                Toggle("", isOn: $maskOn)
                    .labelsHidden()
                    .tint(.amberGlow)
                    .onChange(of: maskOn) { newVal in
                        guard !isHydrating else { return }
                        ble.haptic(.light)
                        ble.setCornerMask(on: newVal, start: Int(maskStart), end: Int(maskEnd), preview: newVal, live: false)
                    }
            }

            // 实时可视化的 3 米灯带位置条（高亮被灭掉的转角缺口）
            ledStripMiniVisualizer

            // 起点精调（滑块实时预览 + 逐颗 +/- 按钮）
            ledIndexAdjuster(
                title: "熄灯起点",
                value: $maskStart,
                isDragging: $isDraggingMaskStart,
                range: 0...maxLedIndex,
                disabled: !maskOn
            ) { live in
                if maskStart > maskEnd { maskEnd = maskStart }
                ble.setCornerMask(on: maskOn, start: Int(maskStart), end: Int(maskEnd), preview: true, live: live)
            }

            // 终点精调（滑块实时预览 + 逐颗 +/- 按钮）
            ledIndexAdjuster(
                title: "熄灯终点",
                value: $maskEnd,
                isDragging: $isDraggingMaskEnd,
                range: 0...maxLedIndex,
                disabled: !maskOn
            ) { live in
                if maskEnd < maskStart { maskStart = maskEnd }
                ble.setCornerMask(on: maskOn, start: Int(maskStart), end: Int(maskEnd), preview: true, live: live)
            }

            HStack {
                Text(
                    maskOn
                        ? "当前共熄灭 \(maskedCount) 颗灯珠（第 \(Int(min(maskStart, maskEnd))) ~ \(Int(max(maskStart, maskEnd))) 颗）"
                        : "打开开关后拖动滑块，看着床角即可实时对齐黑口"
                )
                .font(.system(size: 12))
                .foregroundColor(maskOn ? .amberGlow : .white.opacity(0.5))
                Spacer()
            }
        }
        .padding(16)
        .background(cardBg)
    }

    private var ledStripMiniVisualizer: some View {
        let totalDots = 45
        let lo = Int(min(maskStart, maskEnd))
        let hi = Int(max(maskStart, maskEnd))
        let split = Int(splitIdx)

        return VStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(0..<totalDots, id: \.self) { i in
                    let ledIdx = Int(round(Double(i) / Double(totalDots - 1) * maxLedIndex))
                    let isMasked = maskOn && (ledIdx >= lo && ledIdx <= hi)
                    let isWall = swapZone ? (ledIdx >= split) : (ledIdx < split)

                    RoundedRectangle(cornerRadius: 2)
                        .fill(
                            isMasked
                                ? Color.black
                                : (isWall ? Color.amberGlow.opacity(0.9) : Color.cyan.opacity(0.85))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 2)
                                .stroke(isMasked ? Color.red.opacity(0.65) : Color.clear, lineWidth: 1)
                        )
                        .frame(height: 12)
                }
            }
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.5)))

            HStack {
                Text("灯头 (0)")
                Spacer()
                Text("红框 = 熄灭灯珠")
                    .foregroundColor(.red.opacity(0.85))
                Spacer()
                Text("灯尾 (\(Int(maxLedIndex)))")
            }
            .font(.system(size: 10))
            .foregroundColor(.white.opacity(0.45))
        }
    }

    // MARK: - 2. L 型靠墙/小桌拐点校准

    private var splitCalibrationCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("L 型靠墙 / 小桌拐点校准")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                Button {
                    ble.haptic(.light)
                    ble.setSplitConfig(split: Int(splitIdx), swap: swapZone, preview: true, live: false)
                    ble.showToast("已亮起 3 秒暖橙(靠墙) / 冰蓝(小桌)供对位")
                } label: {
                    Text("亮灯 3 秒校准")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.black)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.cyan))
                }
                .buttonStyle(.plain)
            }

            ledIndexAdjuster(
                title: "拐点分界灯珠",
                value: $splitIdx,
                isDragging: $isDraggingSplit,
                range: 1...maxLedIndex,
                disabled: false
            ) { live in
                ble.setSplitConfig(split: Int(splitIdx), swap: swapZone, preview: true, live: live)
            }

            Toggle(isOn: $swapZone) {
                Text("对调「靠墙长边」与「小桌短边」方向")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.82))
            }
            .tint(.cyan)
            .onChange(of: swapZone) { newVal in
                guard !isHydrating else { return }
                ble.setSplitConfig(split: Int(splitIdx), swap: newVal, preview: true, live: false)
            }
        }
        .padding(16)
        .background(cardBg)
    }

    // MARK: - 3. 最大供电电流档位 (2.5A / 3.2A / 4.0A)

    private var powerCapCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("最大供电功率档位")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)

            HStack(spacing: 8) {
                powerTierButton(title: "2.5A", sub: "稳妥省电", ma: 2500)
                powerTierButton(title: "3.2A", sub: "推荐平衡", ma: 3200)
                powerTierButton(title: "4.0A", sub: "高亮模式", ma: 4000)
            }

            Text("提示：切换 3.2A / 4.0A 全亮白光 2 分钟后，顺手摸一下胶带缠线处是否发烫，温热正常、烫手请降回 2.5A。")
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(cardBg)
    }

    private func powerTierButton(title: String, sub: String, ma: Int) -> some View {
        let selected = abs(ble.state.maxMa - ma) < 250
        return Button {
            ble.setMaxMa(ma)
        } label: {
            VStack(spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .bold).monospacedDigit())
                    .foregroundColor(selected ? .black : .white)
                Text(sub)
                    .font(.system(size: 11))
                    .foregroundColor(selected ? .black.opacity(0.75) : .white.opacity(0.55))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected ? Color.amberGlow : Color.white.opacity(0.07))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 4. Wi-Fi 热点管理与固件版本

    private var systemInfoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $wifiOn) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("保留 DormLight Wi-Fi 热点")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white)
                    Text("关掉更省电；需要升级固件时，长按板子 BOOT 键 4 秒可随时重新打开")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.5))
                }
            }
            .tint(.green)
            .onChange(of: wifiOn) { newVal in
                guard !isHydrating else { return }
                ble.setWifiEnabled(newVal)
            }

            Divider().background(Color.white.opacity(0.08))

            HStack {
                Text("板子固件版本")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.65))
                Spacer()
                Text("v\(ble.state.ver)")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundColor(.white)
            }

            HStack {
                Text("无线固件升级地址")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.65))
                Spacer()
                Text("http://192.168.4.1/update")
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundColor(.cyan)
            }
        }
        .padding(16)
        .background(cardBg)
    }

    // MARK: - 逐颗微调滑块组件 (解决手机手指难精确拖单颗灯珠的问题)

    private func ledIndexAdjuster(
        title: String,
        value: Binding<Double>,
        isDragging: Binding<Bool>,
        range: ClosedRange<Double>,
        disabled: Bool,
        onCommit: @escaping (Bool) -> Void
    ) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(disabled ? 0.35 : 0.85))
                Spacer()
                HStack(spacing: 8) {
                    stepButton("−", disabled: disabled) {
                        value.wrappedValue = max(range.lowerBound, value.wrappedValue - 1)
                        onCommit(false)
                    }
                    Text("第 \(Int(value.wrappedValue)) 颗")
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundColor(.white.opacity(disabled ? 0.35 : 1))
                        .frame(minWidth: 68)
                    stepButton("+", disabled: disabled) {
                        value.wrappedValue = min(range.upperBound, value.wrappedValue + 1)
                        onCommit(false)
                    }
                }
            }

            Slider(value: value, in: range, step: 1) { editing in
                isDragging.wrappedValue = editing
                if !editing {
                    onCommit(false)
                }
            }
            .onChange(of: value.wrappedValue) { _ in
                guard isDragging.wrappedValue else { return }
                onCommit(true)
            }
            .tint(.amberGlow)
            .disabled(disabled)
            .opacity(disabled ? 0.4 : 1.0)
        }
    }

    private func stepButton(_ label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            ble.haptic(.light)
            action()
        } label: {
            Text(label)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 30, height: 28)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1.0)
    }

    private var cardBg: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.white.opacity(0.055))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
    }

    private func syncFromBle() {
        isHydrating = true
        maskOn = ble.state.maskOn
        maskStart = Double(ble.state.maskStart)
        maskEnd = Double(ble.state.maskEnd)
        splitIdx = Double(ble.state.splitIdx)
        swapZone = ble.state.swapZone
        wifiOn = ble.state.wifiOn
        DispatchQueue.main.async { isHydrating = false }
    }
}
