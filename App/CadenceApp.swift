import SwiftUI
import WidgetKit

@main
struct CadenceApp: App {
    @StateObject private var model = AppModel()
    @AppStorage("settings.appearance") private var appearanceRaw = AppearanceMode.system.rawValue
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(colorScheme)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                model.refreshNotifications()
            }
            model.setAppActive(phase == .active)
        }
    }

    private var colorScheme: ColorScheme? {
        AppearanceMode(rawValue: appearanceRaw)?.colorScheme
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            DashboardView()
            if model.showsExpiryFlash {
                Color.red.opacity(0.55)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: model.showsExpiryFlash)
    }
}

