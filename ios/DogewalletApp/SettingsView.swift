import Combine
import SwiftUI
import DogewalletCore

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var apiURL = ""
    @State private var confirmWipe = false
    @State private var error: String?
    @State private var revealSession = RevealSession.hidden
    @State private var now = Date().timeIntervalSince1970

    var body: some View {
        NavigationStack {
            Form {
                Section("Privacy") {
                    Text(PrivacyNotice.singleAddress)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Network") {
                    Picker("Network", selection: Binding(
                        get: { model.network },
                        set: { model.setNetwork($0) }
                    )) {
                        Text("Mainnet").tag(DogecoinNetwork.mainnet)
                        Text("Testnet").tag(DogecoinNetwork.testnet)
                    }
                    .pickerStyle(.segmented)
                    if model.network.isTestnet {
                        Text("TESTNET is active. Addresses start with n.")
                            .font(.footnote)
                            .foregroundStyle(DogeTheme.testnet)
                    }
                }
                Section("API") {
                    TextField("API base URL", text: $apiURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .submitLabel(.done)
                    Button("Save API URL") {
                        Task {
                            do {
                                try await model.setAPIBaseURL(apiURL)
                            } catch {
                                self.error = error.localizedDescription
                            }
                        }
                    }
                    Text("Leave blank to restore the default endpoint for this network.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Recovery") {
                    Button("Reveal recovery phrase") {
                        Task {
                            do {
                                let phrase = try await model.revealMnemonic()
                                now = Date().timeIntervalSince1970
                                revealSession = RevealSessionMachine.reveal(phrase, now: now)
                            } catch {
                                self.error = error.localizedDescription
                            }
                        }
                    }
                    if let phrase = revealSession.phrase {
                        Text(phrase)
                            .font(.body.monospaced())
                            .textSelection(.disabled)
                        Text("Auto-hides in \(revealSession.remainingSeconds(now: now))s")
                            .font(.footnote)
                            .foregroundStyle(DogeTheme.muted)
                        Button("Hide phrase") {
                            revealSession = RevealSessionMachine.hide(revealSession)
                        }
                    }
                }
                Section {
                    Button("Wipe wallet", role: .destructive) {
                        confirmWipe = true
                    }
                } footer: {
                    Text("This removes the recovery phrase from this device. You can restore it only with your backup.")
                }
                Section {
                    Text("Dogewallet v\(AppVersion.short)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        clearReveal()
                        dismiss()
                    }
                }
            }
            .onAppear { apiURL = model.apiBaseURL }
            .onDisappear { clearReveal() }
            .onChange(of: model.network) { _ in apiURL = model.apiBaseURL }
            .onChange(of: scenePhase) { phase in
                if phase != .active {
                    clearReveal()
                }
            }
            .onChange(of: model.isLocked) { locked in
                if locked {
                    clearReveal()
                }
            }
            .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { date in
                now = date.timeIntervalSince1970
                revealSession = RevealSessionMachine.tick(revealSession, now: now)
            }
            .alert("Wipe wallet?", isPresented: $confirmWipe) {
                Button("Wipe", role: .destructive) {
                    Task {
                        do {
                            try await model.wipe()
                            clearReveal()
                            dismiss()
                        } catch {
                            self.error = error.localizedDescription
                        }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This deletes the wallet from this device.")
            }
            .alert("Settings", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }

    private func clearReveal() {
        revealSession = RevealSessionMachine.dismiss(revealSession)
    }
}
