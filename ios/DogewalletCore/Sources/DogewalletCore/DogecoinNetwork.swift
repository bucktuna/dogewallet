import Foundation

public enum DogecoinNetwork: String, Codable, CaseIterable, Sendable {
    case mainnet
    case testnet

    public var displayName: String {
        switch self {
        case .mainnet: return "Mainnet"
        case .testnet: return "Testnet"
        }
    }

    public var coinType: Int {
        switch self {
        case .mainnet: return 3
        case .testnet: return 1
        }
    }

    public var derivationPath: String {
        "m/44'/\(coinType)'/0'/0/0"
    }

    public var p2pkhVersion: UInt8 {
        switch self {
        case .mainnet: return 0x1e
        case .testnet: return 0x71
        }
    }

    public var p2shVersion: UInt8 {
        switch self {
        case .mainnet: return 0x16
        case .testnet: return 0xc4
        }
    }

    public var wifVersion: UInt8 {
        switch self {
        case .mainnet: return 0x9e
        case .testnet: return 0xf1
        }
    }

    public var defaultAPIBaseURL: String {
        switch self {
        case .mainnet: return "https://api.blockcypher.com/v1/doge/main"
        case .testnet: return "https://doge-electrs-testnet-demo.qed.me"
        }
    }

    public var isTestnet: Bool { self == .testnet }
}
