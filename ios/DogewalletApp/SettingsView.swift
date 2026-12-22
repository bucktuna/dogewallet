import SwiftUI
import DogewalletCore

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var apiURL = ""
    @State private var confirmWipe = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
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
                    Button("Save API URL") {
                        model.setAPIBaseURL(apiURL)
                    }
                    Text("Leave blank to restore the default endpoint for this network.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Recovery") {
                    Button("Reveal recovery phrase") {
                        Task {
                            do {
                                try await model.revealMnemonic()
                            } catch {
                                self.error = error.localizedDescription
                            }
                        }
                    }
                    if let phrase = model.revealedMnemonic {
                        Text(phrase)
                            .font(.body.monospaced())
                            .textSelection(.enabled)
                        Button("Hide phrase") { model.hideMnemonic() }
                    }
                }
                Section {
                    Button("Wipe wallet", role: .destructive) {
                        confirmWipe = true
                    }
                } footer: {
                    Text("This removes the recovery phrase from this device. You can restore it only with your backup.")
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { apiURL = model.apiBaseURL }
            .onChange(of: model.network) { _ in apiURL = model.apiBaseURL }
            .alert("Wipe wallet?", isPresented: $confirmWipe) {
                Button("Wipe", role: .destructive) {
                    model.wipe()
                    dismiss()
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
}
