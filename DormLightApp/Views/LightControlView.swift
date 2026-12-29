import SwiftUI
import UIKit

struct LightControlView: View {
    @EnvironmentObject var ble: BLEManager

    @State private var activeTab: LightSubTab = .white
    @State private var dualIsGradient: Bool = false

    // 双区与渐变局部拾色状态
    @State private var wallColor: Color = Color.fromRGB(255, 140, 40)
    @State private var deskColor: Color = Color.fromRGB(255, 232, 200)
    @State private var gradColor1: Color = Color.fromRGB(255, 90, 20)
    @State private var gradColor2: Color = Color.fromRGB(110, 60, 255)
    @State private var gradSpeedDraft: Double = 0
    @State private var ambientSpeedDraft: Double = 50
    @State private var isEditingGradSpeed = false
    @State private var isEditingAmbientSpeed = false
    @State private var isHydrating = false

    // 彩光面板当前坐标
    @State private var colorHue: Double = 0.08
    @State private var colorSat: Double = 0.78

    var body: some View {
        ZStack {
            // 深邃宿舍护眼底色 + 随灯色呼吸的顶部氛围光晕
            Color(red: 0.055, green: 0.062, blue: 0.086)
                .ignoresSafeArea()

            RadialGradient(
                colors: [
                    (ble.state.isOn ? ble.state.accentColor : Color.clear).opacity(0.26),
                    Color.clear
                ],
                center: .top,
                startRadius: 10,
                endRadius: 340
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.35), value: ble.state.mode)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    headerBar
                    modeSegmentBar
                    mainTouchArea
                    GlobalBrightnessSlider()
                    quickScenesSection
                    quickSleepTimerBar
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
        }
        .onAppear {
            syncLocalControlsFromState()
        }
        .onChange(of: ble.state.mode) { newMode in
            switch newMode {
            case "study":    activeTab = .white
            case "custom":   activeTab = .color
            case "dual":     activeTab = .dual; dualIsGradient = false
            case "gradient": activeTab = .dual; dualIsGradient = true
            case "ambient":  activeTab = .fx
            default: break
            }
        }
        .onChange(of: ble.state.wall) { _ in syncDualColors() }
        .onChange(of: ble.state.desk) { _ in syncDualColors() }
    }

    // MARK: - 顶栏：名称 + 蓝牙状态 + 圆形总开关

    private var headerBar: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("床上灯")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.white)

                HStack(spacing: 8) {
                    Button {
                        if ble.connectionStatus != .connected {
                            ble.reconnect()
                        } else {
                            ble.requestStatus()
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(ble.connectionStatus.dotColor)
                                .frame(width: 7, height: 7)
                            Text(ble.connectionStatus.label)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white.opacity(0.8))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                    }

                    Text(ble.state.modeDisplayTitle)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.55))
                        .lineLimit(1)
                }
            }

            Spacer()

            // 大号实体手感圆形总开关
            Button {
                ble.togglePower()
            } label: {
                ZStack {
                    Circle()
                        .fill(ble.state.isOn ? ble.state.accentColor : Color.white.opacity(0.09))
                        .frame(width: 52, height: 52)
                        .overlay(
                            Circle()
                                .stroke(
                                    ble.state.isOn ? Color.white.opacity(0.35) : Color.white.opacity(0.14),
                                    lineWidth: 1.5
                                )
                        )
                        .shadow(
                            color: ble.state.isOn ? ble.state.accentColor.opacity(0.45) : .clear,
                            radius: 14, y: 2
                        )

                    Image(systemName: "power")
                        .font(.system(size: 21, weight: .bold))
                        .foregroundColor(ble.state.isOn ? Color.black.opacity(0.85) : Color.white.opacity(0.75))
                }
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 顶部四选一模式胶囊（切模式自动继承同一全局亮度）

    private var modeSegmentBar: some View {
        HStack(spacing: 6) {
            ForEach(LightSubTab.allCases) { tab in
                let selected = (activeTab == tab)
                Button {
                    ble.haptic(.light)
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        activeTab = tab
                    }
                    activateSubTab(tab)
                } label: {
                    Text(tab.rawValue)
                        .font(.system(size: 14, weight: selected ? .semibold : .medium))
                        .foregroundColor(selected ? .white : .white.opacity(0.55))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(selected ? Color.white.opacity(0.15) : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private func activateSubTab(_ tab: LightSubTab) {
        switch tab {
        case .white:
            ble.setStudy(kelvin: ble.state.studyKelvin)
        case .color:
            ble.setCustomColor(r: ble.state.customR, g: ble.state.customG, b: ble.state.customB)
        case .dual:
            if dualIsGradient {
                let c1 = gradColor1.toRGBInt()
                let c2 = gradColor2.toRGBInt()
                ble.setGradient(c1: c1, c2: c2, speed: Int(gradSpeedDraft))
            } else {
                ble.setDualZone(wall: wallColor.toRGBInt(), desk: deskColor.toRGBInt())
            }
        case .fx:
            ble.setAmbient(fx: ble.state.ambientFx, speed: Int(ambientSpeedDraft))
        }
    }

    // MARK: - 主交互色板区域

    @ViewBuilder
    private var mainTouchArea: some View {
        switch activeTab {
        case .white:
            whiteKelvinPad
        case .color:
            colorTouchPad
        case .dual:
            dualAndGradientPanel
        case .fx:
            ambientEffectPanel
        }
    }

    // 1. 米家风：大面积冷暖色温触控板
    private var whiteKelvinPad: some View {
        VStack(spacing: 12) {
            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let t = max(0, min(1, Double(ble.state.studyKelvin - 2700) / Double(6500 - 2700)))
                let thumbX = max(20, min(w - 20, w * CGFloat(t)))

                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 1.0, green: 0.62, blue: 0.24), // 2700K
                                    Color(red: 1.0, green: 0.89, blue: 0.72), // 4300K
                                    Color(red: 0.85, green: 0.93, blue: 1.0)  // 6500K
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(Color.white.opacity(0.18), lineWidth: 1)
                        )

                    // 顶部实时色温读数胶囊
                    VStack {
                        HStack {
                            Text("左右滑动调冷暖 · \(ble.state.studyKelvin)K")
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Color.black.opacity(0.36)))
                            Spacer()
                        }
                        Spacer()
                        HStack {
                            Text("2700K 暖黄")
                            Spacer()
                            Text("4300K 护眼")
                            Spacer()
                            Text("6500K 清爽白")
                        }
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Color.black.opacity(0.55))
                    }
                    .padding(14)

                    // 拖动手柄圆环
                    Circle()
                        .fill(Color.fromKelvin(ble.state.studyKelvin))
                        .frame(width: 34, height: 34)
                        .overlay(Circle().stroke(Color.white, lineWidth: 4))
                        .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
                        .position(x: thumbX, y: geo.size.height * 0.52)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            let ratio = max(0, min(1, v.location.x / w))
                            let k = Int(round(2700 + Double(ratio) * 3800))
                            ble.setStudy(kelvin: k, live: true)
                        }
                        .onEnded { v in
                            let ratio = max(0, min(1, v.location.x / w))
                            let k = Int(round(2700 + Double(ratio) * 3800))
                            ble.setStudy(kelvin: k, live: false)
                        }
                )
            }
            .frame(height: 196)

            // 区域速选：全L条 / 只亮靠墙 / 只亮小桌
            zoneSelectorRow(selected: ble.state.studyZone) { z in
                ble.haptic(.light)
                ble.setStudy(kelvin: ble.state.studyKelvin, zone: z, live: false)
            }
        }
    }

    // 2. 米家风：大面积 2D 彩光触控色板 + 6 个高颜值常用色点
    private var colorTouchPad: some View {
        VStack(spacing: 12) {
            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let h = max(1, geo.size.height)
                let thumbX = max(18, min(w - 18, w * CGFloat(colorHue)))
                let thumbY = max(18, min(h - 18, h * CGFloat(colorSat)))

                ZStack {
                    // 水平色相渐变
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(hue: 0.00, saturation: 1, brightness: 1),
                                    Color(hue: 0.14, saturation: 1, brightness: 1),
                                    Color(hue: 0.30, saturation: 1, brightness: 1),
                                    Color(hue: 0.48, saturation: 1, brightness: 1),
                                    Color(hue: 0.62, saturation: 1, brightness: 1),
                                    Color(hue: 0.78, saturation: 1, brightness: 1),
                                    Color(hue: 0.92, saturation: 1, brightness: 1),
                                    Color(hue: 1.00, saturation: 1, brightness: 1)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        // 垂直饱和度蒙层（上浅柔白，下高饱和彩光）
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [Color.white.opacity(0.88), Color.white.opacity(0.0)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(Color.white.opacity(0.18), lineWidth: 1)
                        )

                    VStack {
                        HStack {
                            Text("随意拖动选色 · 上柔下浓")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Color.black.opacity(0.38)))
                            Spacer()
                        }
                        Spacer()
                    }
                    .padding(14)

                    Circle()
                        .fill(Color.fromRGB(ble.state.customR, ble.state.customG, ble.state.customB))
                        .frame(width: 34, height: 34)
                        .overlay(Circle().stroke(Color.white, lineWidth: 4))
                        .shadow(color: .black.opacity(0.4), radius: 8, y: 2)
                        .position(x: thumbX, y: thumbY)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            let nx = max(0, min(1, Double(v.location.x / w)))
                            let ny = max(0.08, min(1, Double(v.location.y / h)))
                            colorHue = nx
                            colorSat = ny
                            let rgb = Color.rgbFromHSB(hue: nx, saturation: ny, brightness: 1.0)
                            ble.setCustomColor(r: rgb.0, g: rgb.1, b: rgb.2, live: true)
                        }
                        .onEnded { v in
                            let nx = max(0, min(1, Double(v.location.x / w)))
                            let ny = max(0.08, min(1, Double(v.location.y / h)))
                            colorHue = nx
                            colorSat = ny
                            let rgb = Color.rgbFromHSB(hue: nx, saturation: ny, brightness: 1.0)
                            ble.setCustomColor(r: rgb.0, g: rgb.1, b: rgb.2, live: false)
                        }
                )
            }
            .frame(height: 196)

            // 6 个高颜值常用彩光圆点
            HStack(spacing: 10) {
                ForEach(kQuickColorSwatches) { sw in
                    Button {
                        ble.haptic(.light)
                        ble.setCustomColor(r: sw.r, g: sw.g, b: sw.b, live: false)
                        syncHSBFromCustomRGB()
                    } label: {
                        VStack(spacing: 4) {
                            Circle()
                                .fill(sw.color)
                                .frame(width: 32, height: 32)
                                .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 1.5))
                            Text(sw.name)
                                .font(.system(size: 10))
                                .foregroundColor(.white.opacity(0.65))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
            }

            zoneSelectorRow(selected: ble.state.customZone) { z in
                ble.haptic(.light)
                ble.setCustomColor(r: ble.state.customR, g: ble.state.customG, b: ble.state.customB, zone: z, live: false)
            }
        }
    }

    // 3. 双区独立配色 / 双色流动渐变（同样由下方唯一全局亮度条控制）
    private var dualAndGradientPanel: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                subChip("L 型双区独立配色", active: !dualIsGradient) {
                    dualIsGradient = false
                    ble.setDualZone(wall: wallColor.toRGBInt(), desk: deskColor.toRGBInt())
                }
                subChip("双色流动渐变", active: dualIsGradient) {
                    dualIsGradient = true
                    ble.setGradient(c1: gradColor1.toRGBInt(), c2: gradColor2.toRGBInt(), speed: Int(gradSpeedDraft))
                }
            }

            if !dualIsGradient {
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        colorPickerCard(title: "靠墙长边", subtitle: "点色块选颜色", selection: $wallColor) {
                            ble.setDualZone(wall: wallColor.toRGBInt(), desk: deskColor.toRGBInt())
                        }
                        colorPickerCard(title: "床尾 / 小桌短边", subtitle: "点色块选颜色", selection: $deskColor) {
                            ble.setDualZone(wall: wallColor.toRGBInt(), desk: deskColor.toRGBInt())
                        }
                    }

                    // 两个好看的快捷双区搭配
                    HStack(spacing: 8) {
                        presetMiniButton("靠墙暖黄 + 小桌白光") {
                            wallColor = Color.fromRGB(255, 130, 35)
                            deskColor = Color.fromRGB(255, 240, 210)
                            ble.setDualZone(wall: (255, 130, 35), desk: (255, 240, 210))
                        }
                        presetMiniButton("日落橙 + 氛围紫") {
                            wallColor = Color.fromRGB(255, 95, 25)
                            deskColor = Color.fromRGB(130, 65, 255)
                            ble.setDualZone(wall: (255, 95, 25), desk: (130, 65, 255))
                        }
                    }
                }
                .padding(14)
                .background(cardBackground)
            } else {
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        colorPickerCard(title: "渐变起始色", subtitle: "点色块选颜色", selection: $gradColor1) {
                            ble.setGradient(c1: gradColor1.toRGBInt(), c2: gradColor2.toRGBInt(), speed: Int(gradSpeedDraft))
                        }
                        colorPickerCard(title: "渐变结束色", subtitle: "点色块选颜色", selection: $gradColor2) {
                            ble.setGradient(c1: gradColor1.toRGBInt(), c2: gradColor2.toRGBInt(), speed: Int(gradSpeedDraft))
                        }
                    }

                    VStack(spacing: 6) {
                        HStack {
                            Text("流动速度")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.white.opacity(0.75))
                            Spacer()
                            Text(Int(gradSpeedDraft) == 0 ? "静态渐变" : "\(Int(gradSpeedDraft))%")
                                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundColor(.white.opacity(0.85))
                        }
                        Slider(value: $gradSpeedDraft, in: 0...100, step: 1) { editing in
                            isEditingGradSpeed = editing
                            if !editing {
                                ble.setGradient(
                                    c1: gradColor1.toRGBInt(),
                                    c2: gradColor2.toRGBInt(),
                                    speed: Int(gradSpeedDraft),
                                    live: false
                                )
                            }
                        }
                        .onChange(of: gradSpeedDraft) { newVal in
                            guard isEditingGradSpeed else { return }
                            ble.setGradient(
                                c1: gradColor1.toRGBInt(),
                                c2: gradColor2.toRGBInt(),
                                speed: Int(newVal),
                                live: true
                            )
                        }
                        .tint(gradColor1)
                    }
                }
                .padding(14)
                .background(cardBackground)
            }
        }
    }

    // 4. 5 种氛围动效（无冗余亮度滑块，仅保留速度条）
    private var ambientEffectPanel: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(AmbientEffect.allCases) { fx in
                    let active = (ble.state.mode == "ambient" && ble.state.ambientFx == fx.rawValue)
                    Button {
                        ble.haptic(.light)
                        ble.setAmbient(fx: fx.rawValue, speed: Int(ambientSpeedDraft), live: false)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: fx.symbol)
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(active ? .black : fx.tint)
                                .frame(width: 34, height: 34)
                                .background(
                                    Circle().fill(active ? fx.tint : fx.tint.opacity(0.16))
                                )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(fx.name)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(.white)
                                Text(fx.subtitle)
                                    .font(.system(size: 10))
                                    .foregroundColor(.white.opacity(0.55))
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(11)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(active ? Color.white.opacity(0.14) : Color.white.opacity(0.05))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(active ? fx.tint.opacity(0.75) : Color.white.opacity(0.08), lineWidth: 1.2)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            // 单一动效速度滑块
            VStack(spacing: 6) {
                HStack {
                    Text("动效速度")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.78))
                    Spacer()
                    Text("\(Int(ambientSpeedDraft))%")
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundColor(.white.opacity(0.85))
                }
                Slider(value: $ambientSpeedDraft, in: 5...100, step: 1) { editing in
                    isEditingAmbientSpeed = editing
                    if !editing {
                        ble.setAmbient(fx: ble.state.ambientFx, speed: Int(ambientSpeedDraft), live: false)
                    }
                }
                .onChange(of: ambientSpeedDraft) { newVal in
                    guard isEditingAmbientSpeed else { return }
                    ble.setAmbient(fx: ble.state.ambientFx, speed: Int(newVal), live: true)
                }
                .tint(ble.state.accentColor)
            }
            .padding(14)
            .background(cardBackground)
        }
    }

    // MARK: - 一键常用场景 (2x2 米家风圆角卡片)

    private var quickScenesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("一键场景")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.65))
                .padding(.horizontal, 4)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                sceneCard(
                    title: "学习护眼",
                    subtitle: "4500K · 舒适白光",
                    dot: Color.fromKelvin(4500),
                    active: ble.state.mode == "study" && abs(ble.state.studyKelvin - 4500) <= 250
                ) {
                    ble.haptic(.light)
                    activeTab = .white
                    ble.setStudy(kelvin: 4500, zone: 0, bri: 195)
                }

                sceneCard(
                    title: "睡前暖光",
                    subtitle: "2800K · 柔和放松",
                    dot: Color.fromKelvin(2800),
                    active: ble.state.mode == "study" && ble.state.studyKelvin <= 3000
                ) {
                    ble.haptic(.light)
                    activeTab = .white
                    ble.setStudy(kelvin: 2800, zone: 0, bri: 115)
                }

                sceneCard(
                    title: "起夜微光",
                    subtitle: "不刺眼极暗暖橘",
                    dot: Color.fromRGB(255, 138, 45),
                    active: ble.state.mode == "night"
                ) {
                    ble.setNight(bri: 18)
                }

                sceneCard(
                    title: "落日氛围",
                    subtitle: "暖橘→深紫柔和渐变",
                    dot: Color.fromRGB(255, 95, 35),
                    active: ble.state.mode == "gradient"
                ) {
                    ble.haptic(.light)
                    activeTab = .dual
                    dualIsGradient = true
                    gradColor1 = Color.fromRGB(255, 92, 22)
                    gradColor2 = Color.fromRGB(130, 58, 255)
                    gradSpeedDraft = 25
                    ble.setGradient(c1: (255, 92, 22), c2: (130, 58, 255), speed: 25, bri: 170)
                }
            }
        }
    }

    // MARK: - 睡前快捷定时关灯条

    private var quickSleepTimerBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "moon.zzz.fill")
                    .font(.system(size: 13))
                    .foregroundColor(.indigo)
                Text("助眠定时关灯（最后 5 分钟渐灭）")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
                Spacer()
                if ble.state.timerSec > 0 {
                    Text("剩 \(max(1, (ble.state.timerSec + 59) / 60)) 分")
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundColor(.amberGlow)
                }
            }

            HStack(spacing: 8) {
                timerButton(label: "15 分", minutes: 15)
                timerButton(label: "30 分", minutes: 30)
                timerButton(label: "60 分", minutes: 60)
                timerButton(label: "取消", minutes: 0)
            }
        }
        .padding(14)
        .background(cardBackground)
    }

    // MARK: - 复用小组件

    private func zoneSelectorRow(selected: Int, onPick: @escaping (Int) -> Void) -> some View {
        let labels = ["全 L 条", "仅靠墙长边", "仅小桌短边"]
        return HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { idx in
                let isSel = (selected == idx)
                Button {
                    onPick(idx)
                } label: {
                    Text(labels[idx])
                        .font(.system(size: 12, weight: isSel ? .semibold : .medium))
                        .foregroundColor(isSel ? .white : .white.opacity(0.55))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isSel ? Color.white.opacity(0.14) : Color.white.opacity(0.05))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(isSel ? Color.white.opacity(0.24) : Color.white.opacity(0.06), lineWidth: 1)
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func sceneCard(title: String, subtitle: String, dot: Color, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Circle()
                    .fill(dot)
                    .frame(width: 30, height: 30)
                    .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 1.5))
                    .shadow(color: active ? dot.opacity(0.55) : .clear, radius: 6)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.52))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(13)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(active ? Color.white.opacity(0.14) : Color.white.opacity(0.055))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(active ? dot.opacity(0.75) : Color.white.opacity(0.08), lineWidth: 1.2)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func colorPickerCard(title: String, subtitle: String, selection: Binding<Color>, onChange: @escaping () -> Void) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.5))
            }
            Spacer()
            ColorPicker("", selection: selection, supportsOpacity: false)
                .labelsHidden()
                .onChange(of: selection.wrappedValue) { _ in
                    guard !isHydrating else { return }
                    onChange()
                }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
    }

    private func subChip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            ble.haptic(.light)
            action()
        } label: {
            Text(title)
                .font(.system(size: 12, weight: active ? .semibold : .medium))
                .foregroundColor(active ? .white : .white.opacity(0.55))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(active ? Color.white.opacity(0.15) : Color.white.opacity(0.05))
                )
        }
        .buttonStyle(.plain)
    }

    private func presetMiniButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            ble.haptic(.light)
            action()
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.82))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                )
        }
        .buttonStyle(.plain)
    }

    private func timerButton(label: String, minutes: Int) -> some View {
        let isRunning = (minutes > 0 && ble.state.timerSec > 0 && abs(ble.state.timerSec - minutes * 60) < 90)
        return Button {
            ble.setSleepTimer(minutes: minutes)
        } label: {
            Text(label)
                .font(.system(size: 13, weight: isRunning ? .semibold : .medium))
                .foregroundColor(isRunning ? .amberGlow : .white.opacity(0.82))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isRunning ? Color.amberGlow.opacity(0.18) : Color.white.opacity(0.07))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(isRunning ? Color.amberGlow.opacity(0.5) : Color.clear, lineWidth: 1)
                        )
                )
        }
        .buttonStyle(.plain)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.white.opacity(0.055))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 1)
            )
    }

    // MARK: - 状态同步辅助

    private func syncLocalControlsFromState() {
        isHydrating = true
        syncDualColors()
        gradSpeedDraft = Double(ble.state.gradSpeed)
        ambientSpeedDraft = Double(ble.state.ambientSpeed)
        syncHSBFromCustomRGB()
        DispatchQueue.main.async { isHydrating = false }
    }

    private func syncDualColors() {
        isHydrating = true
        wallColor = Color.fromRGB(ble.state.wall.safe(0, 255), ble.state.wall.safe(1, 140), ble.state.wall.safe(2, 40))
        deskColor = Color.fromRGB(ble.state.desk.safe(0, 255), ble.state.desk.safe(1, 232), ble.state.desk.safe(2, 200))
        gradColor1 = Color.fromRGB(ble.state.grad1.safe(0, 255), ble.state.grad1.safe(1, 90), ble.state.grad1.safe(2, 20))
        gradColor2 = Color.fromRGB(ble.state.grad2.safe(0, 110), ble.state.grad2.safe(1, 60), ble.state.grad2.safe(2, 255))
        DispatchQueue.main.async { isHydrating = false }
    }

    private func syncHSBFromCustomRGB() {
        let ui = UIColor(
            red: CGFloat(ble.state.customR) / 255.0,
            green: CGFloat(ble.state.customG) / 255.0,
            blue: CGFloat(ble.state.customB) / 255.0,
            alpha: 1.0
        )
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        if ui.getHue(&h, saturation: &s, brightness: &b, alpha: &a) {
            colorHue = Double(h)
            colorSat = max(0.08, Double(s))
        }
    }
}
