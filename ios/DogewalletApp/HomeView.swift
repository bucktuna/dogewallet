import SwiftUI
import DogewalletCore

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showReceive = false
    @State private var showSend = false
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if model.network.isTestnet {
                        Text("TESTNET")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(DogeTheme.testnet.opacity(0.15))
                            .foregroundStyle(DogeTheme.testnet)
                            .clipShape(Capsule())
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Balance")
                            .font(.subheadline)
                            .foregroundStyle(DogeTheme.muted)
                        Text("\(Amount.formatDoge(model.balanceKoinu)) DOGE")
                            .font(.system(size: 40, weight: .semibold, design: .rounded))
                            .foregroundStyle(DogeTheme.ink)
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                    }
                    HStack(spacing: 12) {
                        Button("Send") { showSend = true }
                            .buttonStyle(PrimaryButtonStyle())
                        Button("Receive") { showReceive = true }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Activity")
                            .font(.headline)
                        if model.history.isEmpty {
                            Text("No transactions yet.")
                                .foregroundStyle(DogeTheme.muted)
                                .padding(.vertical, 12)
                        } else {
                            ForEach(model.history) { item in
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.incoming ? "Received" : "Sent")
                                            .font(.body.weight(.medium))
                                        Text(shortTx(item.txid))
                                            .font(.caption.monospaced())
                                            .foregroundStyle(DogeTheme.muted)
                                    }
                                    Spacer()
                                    Text("\(item.incoming ? "+" : "")\(Amount.formatDoge(item.amountKoinu))")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(item.incoming ? DogeTheme.goldDeep : DogeTheme.ink)
                                }
                                .padding(.vertical, 8)
                                Divider().overlay(DogeTheme.line)
                            }
                        }
                    }
                    if let error = model.errorMessage {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(DogeTheme.danger)
                    }
                    Text("Dogewallet v\(AppVersion.short)")
                        .font(.caption)
                        .foregroundStyle(DogeTheme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                }
                .padding(24)
            }
            .background(DogeTheme.paper.ignoresSafeArea())
            .navigationTitle("Dogewallet")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .refreshable { await model.refresh() }
            .task { await model.refresh() }
            .sheet(isPresented: $showReceive) { ReceiveView() }
            .sheet(isPresented: $showSend) { SendView() }
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
    }

    private func shortTx(_ txid: String) -> String {
        guard txid.count > 16 else { return txid }
        return "\(txid.prefix(8))…\(txid.suffix(8))"
    }
}
