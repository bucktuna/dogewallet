import SwiftUI
import UIKit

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
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Group {
                if model.hasWallet && model.isLocked {
                    LockView()
                } else if model.hasWallet {
                    HomeView()
                } else {
                    OnboardingView()
                }
            }
            if scenePhase != .active {
                PrivacyCurtain()
            }
        }
        .tint(DogeTheme.goldDeep)
        .background(WindowPrivacyShield(visible: scenePhase != .active))
        .onChange(of: scenePhase) { phase in
            if phase == .background {
                model.lockIfNeeded()
            }
        }
    }
}

struct PrivacyCurtain: View {
    var body: some View {
        ZStack {
            DogeTheme.paper.ignoresSafeArea()
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()
            VStack(spacing: 12) {
                Text("Dogewallet")
                    .font(.system(size: 36, weight: .semibold, design: .rounded))
                    .foregroundStyle(DogeTheme.ink)
                Text("Wallet hidden")
                    .foregroundStyle(DogeTheme.muted)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Covers presented sheets so app-switcher snapshots cannot capture Settings or Send.
private struct WindowPrivacyShield: UIViewRepresentable {
    var visible: Bool

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        DispatchQueue.main.async {
            Self.setVisible(visible, from: uiView)
        }
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: ()) {
        uiView.window?.viewWithTag(shieldTag)?.removeFromSuperview()
    }

    private static let shieldTag = 0xD06E_5EC0

    private static func setVisible(_ visible: Bool, from view: UIView) {
        guard let window = view.window ?? keyWindow() else { return }
        if visible {
            let shield = window.viewWithTag(shieldTag) ?? makeShield(in: window)
            shield.frame = window.bounds
            window.bringSubviewToFront(shield)
        } else {
            window.viewWithTag(shieldTag)?.removeFromSuperview()
        }
    }

    private static func makeShield(in window: UIWindow) -> UIView {
        let shield = UIView(frame: window.bounds)
        shield.tag = shieldTag
        shield.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        shield.backgroundColor = UIColor(DogeTheme.paper)
        shield.isUserInteractionEnabled = true

        let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
        blur.frame = shield.bounds
        blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        shield.addSubview(blur)

        let title = UILabel()
        title.text = "Dogewallet"
        title.font = .systemFont(ofSize: 36, weight: .semibold)
        title.textColor = UIColor(DogeTheme.ink)
        title.textAlignment = .center
        title.translatesAutoresizingMaskIntoConstraints = false
        shield.addSubview(title)
        NSLayoutConstraint.activate([
            title.centerXAnchor.constraint(equalTo: shield.centerXAnchor),
            title.centerYAnchor.constraint(equalTo: shield.centerYAnchor),
        ])
        window.addSubview(shield)
        return shield
    }

    private static func keyWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
    }
}

struct LockView: View {
    @EnvironmentObject private var model: AppModel
    @State private var unlocking = false

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Text("Dogewallet")
                .font(.system(size: 36, weight: .semibold, design: .rounded))
                .foregroundStyle(DogeTheme.ink)
            Text("Unlock to view this wallet.")
                .foregroundStyle(DogeTheme.muted)
            if let error = model.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(DogeTheme.danger)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            Spacer()
            Button(unlocking ? "Unlocking…" : "Unlock Dogewallet") {
                Task { await unlock() }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(unlocking)
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DogeTheme.paper.ignoresSafeArea())
        .task { await unlock() }
    }

    private func unlock() async {
        guard !unlocking else { return }
        unlocking = true
        defer { unlocking = false }
        await model.unlockApp()
    }
}
