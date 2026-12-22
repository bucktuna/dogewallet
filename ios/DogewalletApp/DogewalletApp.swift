import SwiftUI

@main
struct DogewalletApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.light)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            if model.hasWallet {
                HomeView()
            } else {
                OnboardingView()
            }
        }
        .tint(DogeTheme.goldDeep)
    }
}
