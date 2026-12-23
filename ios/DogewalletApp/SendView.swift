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

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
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

                if let txid {
                    Text("Sent")
                        .font(.headline)
                    Text(txid)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                }
                if let error {
                    Text(error).foregroundStyle(DogeTheme.danger).font(.footnote)
                }
                Spacer()
                if txid == nil {
                    Button(preview == nil ? "Review" : "Confirm send") {
                        guard !busy, !model.isPreparingSend, !model.isSending else { return }
                        busy = true
                        Task { await primaryAction() }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(busy || model.isPreparingSend || model.isSending)
                } else {
                    Button("Done") { dismiss() }
                        .buttonStyle(PrimaryButtonStyle())
                }
            }
            .padding(24)
            .background(DogeTheme.paper.ignoresSafeArea())
            .navigationTitle("Send")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .sheet(isPresented: $scanning) {
                QRScannerView { code in
                    applyScanned(code)
                    scanning = false
                }
                .ignoresSafeArea()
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

    private func primaryAction() async {
        defer { busy = false }
        do {
            if let preview {
                let signed = try await model.confirmSend(preview)
                txid = signed.txid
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
