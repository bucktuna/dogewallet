import SwiftUI
import DogewalletCore
import UIKit

struct ReceiveView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if model.network.isTestnet {
                    Text("TESTNET")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(DogeTheme.testnet)
                }
                if let image = QRCodeImage.make(model.address) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 240, height: 240)
                        .padding(16)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                Text(model.address)
                    .font(.footnote.monospaced())
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
                Button(copied ? "Copied" : "Copy address") {
                    UIPasteboard.general.string = model.address
                    copied = true
                }
                .buttonStyle(PrimaryButtonStyle())
                Text(PrivacyNotice.singleAddress)
                    .font(.footnote)
                    .foregroundStyle(DogeTheme.muted)
                    .multilineTextAlignment(.center)
                Spacer()
            }
            .padding(24)
            .background(DogeTheme.paper.ignoresSafeArea())
            .navigationTitle("Receive")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
