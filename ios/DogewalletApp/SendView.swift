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
    @State private var txid: String?
    @State private var error: String?
    @State private var scanning = false
    @State private var busy = false
    @FocusState private var focusedField: SendField?

    private enum SendField: Hashable {
        case recipient
        case amount
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let txid {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Sent!")
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(DogeTheme.ink)
                            Text(txid)
                                .font(.footnote.monospaced())
                                .textSelection(.enabled)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(DogeTheme.gold.opacity(0.18))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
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

                    Text("Amount")
                        .font(.subheadline)
                        .foregroundStyle(DogeTheme.muted)
                    HStack {
                        TextField("0.00", text: $amount)
                            .keyboardType(.decimalPad)
                            .disabled(sendMax)
                            .focused($focusedField, equals: .amount)
                        Button("Max") {
                            sendMax = true
                            amount = ""
                            preview = nil
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    .padding(12)
                    .background(DogeTheme.card)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                    if let preview {
                        VStack(alignment: .leading, spacing: 8) {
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

                    if txid == nil {
                        Button(preview == nil ? "Review" : "Confirm send") {
                            dismissKeyboard()
                            guard !busy, !model.isPreparingSend, !model.isSending else { return }
                            busy = true
                            Task { await primaryAction() }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(busy || model.isPreparingSend || model.isSending)
                        .allowsHitTesting(!(busy || model.isPreparingSend || model.isSending))
                    } else {
                        Button("Done") { dismiss() }
                            .buttonStyle(PrimaryButtonStyle())
                    }
                }
                .padding(24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(DogeTheme.paper.ignoresSafeArea())
            .navigationTitle("Send")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .disabled(busy || model.isPreparingSend || model.isSending)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        dismissKeyboard()
                        if preview == nil, txid == nil, !busy, !model.isPreparingSend, !model.isSending {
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
                recipient = ""
                amount = ""
                sendMax = false
                preview = nil
                txid = nil
                error = nil
            }
            .onChange(of: model.network) { _ in
                recipient = ""
                amount = ""
                sendMax = false
                preview = nil
                txid = nil
                error = nil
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

    private func dismissKeyboard() {
        focusedField = nil
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func primaryAction() async {
        defer { busy = false }
        dismissKeyboard()
        do {
            if model.isSending { return }
            if let preview {
                let signed = try await model.confirmSend(preview)
                txid = signed.txid
                recipient = ""
                amount = ""
                sendMax = false
                self.preview = nil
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
