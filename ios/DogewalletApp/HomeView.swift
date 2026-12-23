import SwiftUI
import DogewalletCore

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var showReceive = false
    @State private var showSend = false
    @State private var showSettings = false

    private var homeRefreshActive: Bool {
        scenePhase == .active && !showSend && !showReceive && !showSettings
    }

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
                    if let confirmation = model.sendConfirmation {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Sent \(Amount.formatDoge(confirmation.amountKoinu)) DOGE")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(DogeTheme.ink)
                            Text(shortTx(confirmation.txid))
                                .font(.caption.monospaced())
                                .foregroundStyle(DogeTheme.muted)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(DogeTheme.gold.opacity(0.18))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .onTapGesture { model.clearSendConfirmation() }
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
                        TimelineView(.periodic(from: .now, by: 30)) { context in
                            if let label = BalanceFreshness.label(
                                isRefreshing: model.isRefreshing,
                                isRateLimited: model.isRateLimited,
                                lastSyncedAt: model.lastSyncedAt,
                                now: context.date
                            ) {
                                Text(label)
                                    .font(.caption)
                                    .foregroundStyle(DogeTheme.muted)
                            }
                        }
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
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        Task { await model.refresh() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(model.isRefreshing)
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .refreshable { await model.refresh() }
            .task { await model.refresh() }
            .task(id: homeRefreshActive) {
                guard homeRefreshActive else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: model.currentForegroundRefreshIntervalNanoseconds)
                    guard !Task.isCancelled, homeRefreshActive else { return }
                    await model.refresh(silent: true)
                }
            }
            .task(id: model.sendConfirmation?.txid) {
                guard model.sendConfirmation != nil else { return }
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                model.clearSendConfirmation()
            }
            .onChange(of: scenePhase) { phase in
                if phase == .active {
                    Task { await model.refreshOnForegroundResume() }
                }
            }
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
