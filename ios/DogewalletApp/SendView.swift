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
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .padding(12)
                .background(DogeTheme.card)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                if let preview {
                    VStack(alignment: .leading, spacing: 8) {
                        summaryRow("Amount", "\(Amount.formatDoge(preview.amountKoinu)) DOGE")
                        summaryRow("Network fee", "\(Amount.formatDoge(preview.feeKoinu)) DOGE")
                        if preview.changeKoinu > 0 {
                            summaryRow("Change", "\(Amount.formatDoge(preview.changeKoinu)) DOGE")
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
                        Task { await primaryAction() }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(busy)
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
            .onChange(of: amount) { _ in
                sendMax = false
                preview = nil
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
        busy = true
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
