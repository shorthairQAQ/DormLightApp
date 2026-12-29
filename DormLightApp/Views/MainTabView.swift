import SwiftUI

struct MainTabView: View {
    @EnvironmentObject var ble: BLEManager
    @State private var selectedTab = 0

    var body: some View {
        ZStack(alignment: .top) {
            TabView(selection: $selectedTab) {
                LightControlView()
                    .tabItem {
                        Label("灯光", systemImage: "lightbulb.fill")
                    }
                    .tag(0)

                AlarmView()
                    .tabItem {
                        Label("日出闹钟", systemImage: "sunrise.fill")
                    }
                    .tag(1)

                SettingsView()
                    .tabItem {
                        Label("灯带设置", systemImage: "slider.horizontal.3")
                    }
                    .tag(2)
            }
            .tint(ble.state.isOn ? ble.state.accentColor : Color(red: 0.98, green: 0.72, blue: 0.30))

            // 顶部浮动轻提示
            if let toast = ble.toastMessage {
                Text(toast)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(
                        Capsule()
                            .fill(Color(red: 0.14, green: 0.16, blue: 0.22).opacity(0.96))
                            .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    )
                    .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
                    .padding(.top, 12)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(99)
            }
        }
    }
}
