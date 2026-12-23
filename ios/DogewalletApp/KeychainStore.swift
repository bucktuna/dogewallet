import Foundation
import LocalAuthentication
import Security
import DogewalletCore

enum KeychainStore {
    private static let service = "app.buck.dogewallet"
    private static let account = "mnemonic"
    private static let presentKey = "walletPresent"

    static func hasMnemonic() -> Bool {
        if UserDefaults.standard.bool(forKey: presentKey) { return true }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecUseAuthenticationUI as String: kSecUseAuthenticationUIFail,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        return status == errSecSuccess || status == errSecInteractionNotAllowed
    }

    static func saveMnemonic(_ mnemonic: String) throws {
        let data = Data(mnemonic.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        var attributesToUpdate: [String: Any] = [
            kSecValueData as String: data,
        ]
        if KeychainSave.updateRewritesAccessibility {
            attributesToUpdate[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        }
        do {
            try KeychainSave.updateThenAdd(
                update: {
                    SecItemUpdate(query as CFDictionary, attributesToUpdate as CFDictionary)
                },
                add: {
                    var add = query
                    add[kSecValueData as String] = data
                    if let access = makeAccessControl() {
                        add[kSecAttrAccessControl as String] = access
                    } else {
                        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
                    }
                    var status = SecItemAdd(add as CFDictionary, nil)
                    if status != errSecSuccess, KeychainSave.shouldFallbackWithoutUserPresence(status) {
                        add.removeValue(forKey: kSecAttrAccessControl as String)
                        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
                        status = SecItemAdd(add as CFDictionary, nil)
                    }
                    return status
                }
            )
        } catch {
            throw WalletAppError.keychain
        }
        UserDefaults.standard.set(true, forKey: presentKey)
    }

    static func loadMnemonic(context: LAContext? = nil) throws -> String? {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        if let context {
            query[kSecUseAuthenticationContext as String] = context
        }
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, var data = item as? Data else {
            throw WalletAppError.keychain
        }
        defer {
            if !data.isEmpty {
                data.resetBytes(in: 0..<data.count)
            }
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw WalletAppError.keychain
        }
        return text
    }

    static func deleteMnemonic() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        UserDefaults.standard.set(false, forKey: presentKey)
    }

    private static func makeAccessControl() -> SecAccessControl? {
        var error: Unmanaged<CFError>?
        let access = SecAccessControlCreateWithFlags(
            nil,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            .userPresence,
            &error
        )
        return access
    }
}

enum WalletAppError: LocalizedError {
    case keychain
    case biometric
    case authUnavailable
    case locked
    case sendInProgress

    var errorDescription: String? {
        switch self {
        case .keychain: return "Could not access the secure wallet store."
        case .biometric: return "Authentication failed."
        case .authUnavailable: return "Set a device passcode or biometric unlock before using Dogewallet."
        case .locked: return "Unlock Dogewallet to continue."
        case .sendInProgress: return "A send is already in progress."
        }
    }
}
