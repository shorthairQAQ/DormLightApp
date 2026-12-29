import SwiftUI

struct AlarmView: View {
    @EnvironmentObject var ble: BLEManager

    @State private var alarmOn = false
    @State private var pickedDate = AlarmView.makeDate(hour: 7, minute: 30)
    @State private var alarmDays = 62 // 周一至周五
    @State private var alarmRepeat = true
    @State private var leadMin = 10
    @State private var holdMin = 30
    @State private var sunriseZone = 0
    @State private var isHydrating = false

    // 周一(bit1)..周六(bit6), 周日(bit0)
    private let dayItems: [(label: String, bit: Int)] = [
        ("一", 1), ("二", 2), ("三", 3), ("四", 4), ("五", 5), ("六", 6), ("日", 0)
    ]

    var body: some View {
        ZStack {
            Color(red: 0.055, green: 0.062, blue: 0.086)
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // 标题
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("日出唤醒闹钟")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(.white)
                            Text("提前模拟自然日出渐亮，告别惊醒")
                                .font(.system(size: 12))
                                .foregroundColor(.white.opacity(0.55))
                        }
                        Spacer()
                    }

                    // 闹钟主卡片
                    VStack(spacing: 16) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("开启日出闹钟")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.white)
                                Text(nextAlarmSummary)
                                    .font(.system(size: 12))
                                    .foregroundColor(alarmOn ? .amberGlow : .white.opacity(0.5))
                            }
                            Spacer()
                            Toggle("", isOn: $alarmOn)
                                .labelsHidden()
                                .tint(.amberGlow)
                                .onChange(of: alarmOn) { _ in pushAlarm() }
                        }

                        DatePicker(
                            "起床时间",
                            selection: $pickedDate,
                            displayedComponents: .hourAndMinute
                        )
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                        .frame(height: 150)
                        .clipped()
                        .onChange(of: pickedDate) { _ in pushAlarm() }

                        // 星期重复选择
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("重复周期")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(.white.opacity(0.75))
                                Spacer()
                                HStack(spacing: 6) {
                                    quickDayPill("工作日", mask: 62, rep: true)
                                    quickDayPill("每天", mask: 127, rep: true)
                                    quickDayPill("仅一次", mask: 127, rep: false)
                                }
                            }

                            HStack(spacing: 8) {
                                ForEach(dayItems, id: \.bit) { item in
                                    let on = (alarmDays & (1 << item.bit)) != 0
                                    Button {
                                        ble.haptic(.light)
                                        let next = alarmDays ^ (1 << item.bit)
                                        if next != 0 {
                                            alarmDays = next
                                            alarmRepeat = true
                                            pushAlarm()
                                        }
                                    } label: {
                                        Text(item.label)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(on ? .black : .white.opacity(0.65))
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 36)
                                            .background(
                                                Circle()
                                                    .fill(on ? Color.amberGlow : Color.white.opacity(0.08))
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(16)
                    .background(cardBg)

                    // 渐亮与保持参数
                    VStack(spacing: 14) {
                        HStack {
                            Text("提前渐亮时长")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.white)
                            Spacer()
                            Picker("", selection: $leadMin) {
                                ForEach([5, 10, 15, 20, 30], id: \.self) { m in
                                    Text("\(m) 分钟").tag(m)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(.amberGlow)
                            .onChange(of: leadMin) { _ in pushAlarm() }
                        }

                        Divider().background(Color.white.opacity(0.08))

                        HStack {
                            Text("亮满后保持时间")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.white)
                            Spacer()
                            Picker("", selection: $holdMin) {
                                ForEach([10, 20, 30, 45, 60], id: \.self) { m in
                                    Text("\(m) 分钟后自动关").tag(m)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(.amberGlow)
                            .onChange(of: holdMin) { _ in pushAlarm() }
                        }

                        Divider().background(Color.white.opacity(0.08))

                        HStack {
                            Text("日出点亮区域")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(.white)
                            Spacer()
                            Picker("", selection: $sunriseZone) {
                                Text("全 L 条").tag(0)
                                Text("仅靠墙长边").tag(1)
                                Text("仅小桌短边").tag(2)
                            }
                            .pickerStyle(.menu)
                            .tint(.amberGlow)
                            .onChange(of: sunriseZone) { _ in pushAlarm() }
                        }
                    }
                    .padding(16)
                    .background(cardBg)

                    // 15 秒日出快速体验按钮
                    Button {
                        ble.previewSunrise()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "sunrise.fill")
                            Text("播放 15 秒日出渐亮预览")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [Color(red: 1.0, green: 0.78, blue: 0.35), Color(red: 0.96, green: 0.54, blue: 0.18)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        )
                    }
                    .buttonStyle(.plain)

                    // 板载时钟校准卡片
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text("灯带内置时钟")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.white)
                                Text(ble.state.rtcOk ? "DS3231 正常" : "软件时钟")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(ble.state.rtcOk ? .green : .orange)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.white.opacity(0.08)))
                            }
                            Text("\(ble.state.date)  \(ble.state.time)")
                                .font(.system(size: 13).monospacedDigit())
                                .foregroundColor(.white.opacity(0.65))
                        }
                        Spacer()
                        Button {
                            ble.syncClockSilent(showNotice: true)
                        } label: {
                            Text("立即校时")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(Color.white.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                    .background(cardBg)
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
        }
        .onAppear { loadFromBle() }
        .onChange(of: ble.state.alarmTime) { _ in loadFromBle() }
    }

    private var nextAlarmSummary: String {
        if !alarmOn { return "已关闭" }
        let comps = Calendar.current.dateComponents([.hour, .minute], from: pickedDate)
        let h = comps.hour ?? 7
        let m = comps.minute ?? 30
        let total = (h * 60 + m - leadMin + 1440) % 1440
        let sh = total / 60
        let sm = total % 60
        return String(format: "%02d:%02d 开始渐亮 → %02d:%02d 达到日出", sh, sm, h, m)
    }

    private func quickDayPill(_ title: String, mask: Int, rep: Bool) -> some View {
        let active = (alarmDays == mask && alarmRepeat == rep)
        return Button {
            ble.haptic(.light)
            alarmDays = mask
            alarmRepeat = rep
            pushAlarm()
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(active ? .black : .white.opacity(0.75))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(active ? Color.amberGlow : Color.white.opacity(0.10)))
        }
        .buttonStyle(.plain)
    }

    private var cardBg: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.white.opacity(0.055))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
    }

    private func loadFromBle() {
        isHydrating = true
        alarmOn = ble.state.alarmOn
        alarmDays = ble.state.alarmDays
        alarmRepeat = ble.state.alarmRepeat
        leadMin = ble.state.leadMin
        holdMin = ble.state.holdMin
        sunriseZone = ble.state.sunriseZone

        let parts = ble.state.alarmTime.split(separator: ":")
        if parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) {
            pickedDate = Self.makeDate(hour: h, minute: m)
        }
        DispatchQueue.main.async { isHydrating = false }
    }

    private func pushAlarm() {
        guard !isHydrating else { return }
        let comps = Calendar.current.dateComponents([.hour, .minute], from: pickedDate)
        ble.saveAlarm(
            on: alarmOn,
            hour: comps.hour ?? 7,
            minute: comps.minute ?? 30,
            days: alarmDays,
            repeatOn: alarmRepeat,
            leadMin: leadMin,
            holdMin: holdMin,
            zone: sunriseZone
        )
    }

    private static func makeDate(hour: Int, minute: Int) -> Date {
        var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        comps.hour = hour
        comps.minute = minute
        return Calendar.current.date(from: comps) ?? Date()
    }
}
