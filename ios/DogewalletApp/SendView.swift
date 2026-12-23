import SwiftUI
import DogewalletCore
import UIKit

struct SendView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var recipient = ""
    @State private var amount = ""
    @State private var sendMax = false
    @State private var preview: SendPreview?
    @State private var error: String?
    @State private var scanning = false
    @State private var busy = false
    @State private var saveAddress = false
    @State private var saveLabel = ""
    @FocusState private var focusedField: SendField?

    private enum SendField: Hashable {
        case recipient
        case amount
        case label
    }

    private var savedForNetwork: [SavedAddress] {
        SavedAddressBook.forNetwork(model.savedAddresses, network: model.network)
    }

    private var parsedRecipient: String? {
        try? DogecoinAddress.parsePaymentURI(recipient, network: model.network).address
    }

    private var savedMatch: SavedAddress? {
        guard let parsedRecipient else { return nil }
        return SavedAddressBook.find(model.savedAddresses, address: parsedRecipient, network: model.network)
    }

    private var canOfferSave: Bool {
        parsedRecipient != nil && savedMatch == nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let error {
                        Text(error)
                            .foregroundStyle(DogeTheme.danger)
                            .font(.footnote.weight(.semibold))
                    }
                    if model.network.isTestnet {
                        Text("TESTNET")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(DogeTheme.testnet)
                    }
                    if !savedForNetwork.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(savedForNetwork) { saved in
                                    HStack(spacing: 6) {
                                        Button(saved.label) {
                                            recipient = saved.address
                                            preview = nil
                                            error = nil
                                            saveAddress = false
                                        }
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(DogeTheme.ink)
                                        Button {
                                            model.removeSavedAddress(saved.address)
                                        } label: {
                                            Text("×")
                                                .font(.body.weight(.semibold))
                                                .foregroundStyle(DogeTheme.muted)
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(DogeTheme.card)
                                    .clipShape(Capsule())
                                }
                            }
                        }
                    }
                    Text("Recipient")
                        .font(.subheadline)
                        .foregroundStyle(DogeTheme.muted)
                    HStack {
                        TextField("D… / 9… / A… address", text: $recipient)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.next)
                            .focused($focusedField, equals: .recipient)
                            .onSubmit { focusedField = .amount }
                        Button("Paste") {
                            if let text = UIPasteboard.general.string {
                                applyScanned(text)
                            }
                        }
                        Button {
                            scanning = true
                        } label: {
                            Image(systemName: "qrcode.viewfinder")
                        }
                    }
                    .padding(12)
                    .background(DogeTheme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                    if canOfferSave {
                        Toggle("Save address", isOn: $saveAddress)
                        if saveAddress {
                            TextField("Label", text: $saveLabel)
                                .focused($focusedField, equals: .label)
                                .onChange(of: saveLabel) { value in
                                    if value.count > SavedAddressBook.maxLabelLength {
                                        saveLabel = String(value.prefix(SavedAddressBook.maxLabelLength))
                                    }
                                }
                                .padding(12)
                                .background(DogeTheme.card)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            Button("Save") {
                                persistSavedAddress()
                            }
                            .font(.subheadline.weight(.semibold))
                        }
                    }

                    Text("Amount")
                        .font(.subheadline)
                        .foregroundStyle(DogeTheme.muted)
                    HStack {
                        TextField("0.00", text: $amount)
                            .keyboardType(.decimalPad)
                            .disabled(sendMax)
                            .focused($focusedField, equals: .amount)
                        Button(sendMax ? "Clear max" : "Max") {
                            sendMax.toggle()
                            if sendMax { amount = "" }
                            preview = nil
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    .padding(12)
                    .background(DogeTheme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                    if let preview {
                        VStack(alignment: .leading, spacing: 8) {
                            if let saved = SavedAddressBook.find(model.savedAddresses, address: preview.recipient, network: model.network) {
                                Text(saved.label)
                                    .font(.subheadline)
                                    .foregroundStyle(DogeTheme.muted)
                            }
                            Text("Recipient")
                                .font(.subheadline)
                                .foregroundStyle(DogeTheme.muted)
                            Text(preview.recipient)
                                .font(.body.monospaced())
                                .textSelection(.enabled)
                            summaryRow("Amount", "\(Amount.formatDoge(preview.amountKoinu)) DOGE")
                            summaryRow("Network fee", "\(Amount.formatDoge(preview.feeKoinu)) DOGE")
                            if preview.changeKoinu > 0 {
                                summaryRow("Change", "\(Amount.formatDoge(preview.changeKoinu)) DOGE")
                            }
                            if preview.highFeeWarning {
                                Text("High fee warning: this transaction pays \(Amount.formatDoge(preview.feeKoinu)) DOGE in fees. Confirm only if you intend to pay this fee.")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(DogeTheme.danger)
                            }
                        }
                        .padding(16)
                        .background(DogeTheme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }

                    Button(preview == nil ? "Review" : "Confirm send") {
                        dismissKeyboard()
                        guard !busy, !model.isPreparingSend, !model.isSending else { return }
                        busy = true
                        Task { await primaryAction() }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(busy || model.isPreparingSend || model.isSending)
                    .allowsHitTesting(!(busy || model.isPreparingSend || model.isSending))
                }
                .padding(24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(DogeTheme.paper.ignoresSafeArea())
            .navigationTitle("Send DOGE")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .disabled(busy || model.isPreparingSend || model.isSending)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        let editingLabel = focusedField == .label
                        dismissKeyboard()
                        if editingLabel { return }
                        if preview == nil, !busy, !model.isPreparingSend, !model.isSending {
                            busy = true
                            Task { await primaryAction() }
                        }
                    }
                }
            }
            .sheet(isPresented: $scanning) {
                QRScannerView { code in
                    applyScanned(code)
                    scanning = false
                }
                .ignoresSafeArea()
            }
            .onChange(of: preview) { newPreview in
                if newPreview != nil {
                    dismissKeyboard()
                }
            }
            .onChange(of: recipient) { _ in preview = nil }
            .onChange(of: amount) { newValue in
                if !newValue.isEmpty {
                    sendMax = false
                }
                preview = nil
            }
            .onChange(of: model.sendDraftEpoch) { _ in
                resetDraft()
            }
            .onChange(of: model.network) { _ in
                resetDraft()
            }
        }
    }

    private func summaryRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(DogeTheme.muted)
            Spacer()
            Text(value).fontWeight(.medium)
        }
    }

    private func applyScanned(_ raw: String) {
        do {
            let parsed = try DogecoinAddress.parsePaymentURI(raw, network: model.network)
            recipient = parsed.address
            if let koinu = parsed.amountKoinu {
                amount = Amount.formatDoge(koinu)
                sendMax = false
            }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func persistSavedAddress() {
        guard let parsedRecipient else { return }
        do {
            try model.saveAddress(parsedRecipient, label: saveLabel)
            saveAddress = false
            saveLabel = ""
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func persistSavedAddressIfNeeded() {
        guard saveAddress, canOfferSave else { return }
        persistSavedAddress()
    }

    private func dismissKeyboard() {
        focusedField = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func resetDraft() {
        recipient = ""
        amount = ""
        sendMax = false
        preview = nil
        error = nil
        saveAddress = false
        saveLabel = ""
    }

    private func primaryAction() async {
        defer { busy = false }
        dismissKeyboard()
        if saveAddress, canOfferSave, saveLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            error = "Enter a short label."
            return
        }
        do {
            if model.isSending { return }
            if let preview {
                _ = try await model.confirmSend(preview)
                persistSavedAddressIfNeeded()
                dismiss()
            } else {
                let address = try DogecoinAddress.parsePaymentURI(recipient, network: model.network).address
                recipient = address
                preview = try await model.previewSend(recipient: address, amountText: amount, sendMax: sendMax)
            }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}
