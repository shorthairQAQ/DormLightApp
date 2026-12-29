import SwiftUI

@main
struct DormLightApp: App {
    @StateObject private var ble = BLEManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .environmentObject(ble)
                .preferredColorScheme(.dark)
                .onChange(of: scenePhase) { phase in
                    if phase == .active {
                        ble.handleSceneActive()
                    }
                }
        }
    }
}
