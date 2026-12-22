import SwiftUI
import DogewalletCore

struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    @State private var path: [OnboardingRoute] = []
    @State private var importText = ""
    @State private var error: String?
    @State private var confirmedBackup = false

    var body: some View {
        NavigationStack(path: $path) {
            VStack(alignment: .leading, spacing: 28) {
                Spacer()
                Text("Dogewallet")
                    .font(.system(size: 42, weight: .semibold, design: .rounded))
                    .foregroundStyle(DogeTheme.ink)
                Text("The simplest Dogecoin wallet.")
                    .font(.title3)
                    .foregroundStyle(DogeTheme.muted)
                Spacer()
                Button("Create wallet") {
                    do {
                        try model.beginCreate()
                        path.append(.backup)
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                Button("Import recovery phrase") {
                    path.append(.importPhrase)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            .padding(28)
            .background(DogeTheme.paper.ignoresSafeArea())
            .navigationDestination(for: OnboardingRoute.self) { route in
                switch route {
                case .backup:
                    backupView
                case .importPhrase:
                    importView
                }
            }
            .alert("Could not continue", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }

    private var backupView: some View {
        let words = (model.pendingMnemonic ?? "").split(separator: " ").map(String.init)
        return VStack(alignment: .leading, spacing: 20) {
            Text("Write these 12 words down")
                .font(.title2.weight(.semibold))
            Text("Anyone with this phrase can spend your Dogecoin. Store it offline.")
                .foregroundStyle(DogeTheme.muted)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                    HStack {
                        Text("\(index + 1)")
                            .foregroundStyle(DogeTheme.muted)
                            .frame(width: 22, alignment: .leading)
                        Text(word)
                            .font(.body.weight(.medium))
                        Spacer()
                    }
                    .padding(12)
                    .background(DogeTheme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            Toggle("I saved my recovery phrase", isOn: $confirmedBackup)
                .tint(DogeTheme.goldDeep)
            Spacer()
            Button("Continue") {
                do { try model.confirmCreate() } catch { self.error = error.localizedDescription }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!confirmedBackup)
        }
        .padding(24)
        .background(DogeTheme.paper.ignoresSafeArea())
    }

    private var importView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Import wallet")
                .font(.title2.weight(.semibold))
            Text("Enter your 12-word recovery phrase.")
                .foregroundStyle(DogeTheme.muted)
            TextEditor(text: $importText)
                .frame(minHeight: 140)
                .padding(8)
                .background(DogeTheme.card)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Spacer()
            Button("Import") {
                do { try model.importMnemonic(importText) } catch { self.error = error.localizedDescription }
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(24)
        .background(DogeTheme.paper.ignoresSafeArea())
    }
}

enum OnboardingRoute: Hashable {
    case backup
    case importPhrase
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(DogeTheme.ink.opacity(configuration.isPressed ? 0.85 : 1))
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(DogeTheme.card)
            .foregroundStyle(DogeTheme.ink)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(DogeTheme.line, lineWidth: 1)
            )
    }
}
