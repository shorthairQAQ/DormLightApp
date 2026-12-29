import SwiftUI

/// 全 App 唯一一根「全局亮度总控」横条（米家 / Yeelight 粗胶囊手感）
struct GlobalBrightnessSlider: View {
    @EnvironmentObject var ble: BLEManager
    @State private var isDragging = false

    private var fillColor: Color {
        ble.state.isOn ? ble.state.accentColor : Color.white.opacity(0.28)
    }

    private var fraction: CGFloat {
        let f = CGFloat(ble.state.bri - 4) / CGFloat(255 - 4)
        return max(0.02, min(1.0, f))
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(ble.state.isOn ? fillColor : .gray)
                    Text("全局亮度")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.82))
                }
                Spacer()
                Text(ble.state.isOn ? "\(ble.state.brightnessPercent)%" : "已关闭（滑动唤醒）")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundColor(ble.state.isOn ? .white : .white.opacity(0.45))
            }
            .padding(.horizontal, 4)

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let activeW = ble.state.isOn ? max(46, width * fraction) : 0

                ZStack(alignment: .leading) {
                    // 轨道底色
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.white.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Color.white.opacity(0.10), lineWidth: 1)
                        )

                    // 发光填充条
                    if ble.state.isOn {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [fillColor.opacity(0.75), fillColor],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: activeW)
                            .shadow(color: fillColor.opacity(isDragging ? 0.45 : 0.22), radius: 10, x: 0, y: 0)
                    }

                    // 左右提示图标
                    HStack {
                        Image(systemName: "sun.min.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(ble.state.isOn ? Color.black.opacity(0.65) : Color.white.opacity(0.35))
                        Spacer()
                        Image(systemName: "sun.max.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(
                                (ble.state.isOn && fraction > 0.86)
                                    ? Color.black.opacity(0.65)
                                    : Color.white.opacity(0.35)
                            )
                    }
                    .padding(.horizontal, 16)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if !isDragging {
                                isDragging = true
                                ble.haptic(.light)
                            }
                            let ratio = max(0.0, min(1.0, value.location.x / width))
                            let bri = Int(round(4.0 + Double(ratio) * 251.0))
                            ble.setGlobalBrightness(bri, live: true)
                        }
                        .onEnded { value in
                            isDragging = false
                            let ratio = max(0.0, min(1.0, value.location.x / width))
                            let bri = Int(round(4.0 + Double(ratio) * 251.0))
                            ble.setGlobalBrightness(bri, live: false)
                        }
                )
            }
            .frame(height: 54)
        }
    }
}
