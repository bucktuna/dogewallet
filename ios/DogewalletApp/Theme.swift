import Foundation
import SwiftUI

enum PrivacyNotice {
    static let singleAddress = "Dogewallet currently uses a single static address for receives and change. Anyone you share this address with, and the configured explorer API, can see this wallet's full balance, transaction history, and request IP. Treat it like a small spending wallet and avoid storing large balances here."
}

enum AppVersion {
    static var short: String {
        let value = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "0.1.7-alpha" : trimmed
    }
}

enum DogeTheme {
    static let paper = Color(red: 0.973, green: 0.957, blue: 0.925)
    static let ink = Color(red: 0.102, green: 0.086, blue: 0.071)
    static let muted = Color(red: 0.478, green: 0.447, blue: 0.408)
    static let gold = Color(red: 0.761, green: 0.651, blue: 0.200)
    static let goldDeep = Color(red: 0.561, green: 0.467, blue: 0.125)
    static let card = Color.white
    static let line = Color(red: 0.890, green: 0.867, blue: 0.820)
    static let danger = Color(red: 0.706, green: 0.137, blue: 0.094)
    static let testnet = Color(red: 0.769, green: 0.451, blue: 0.110)
}
