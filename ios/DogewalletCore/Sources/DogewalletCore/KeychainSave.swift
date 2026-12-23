import Foundation

public enum KeychainSaveError: Error, Equatable {
    case updateFailed(Int32)
    case addFailed(Int32)
}

/// Update-then-add Keychain write. Never deletes an existing item if save fails.
public enum KeychainSave {
    public static let errSecSuccess: Int32 = 0
    public static let errSecUnimplemented: Int32 = -4
    public static let errSecParam: Int32 = -50
    public static let errSecItemNotFound: Int32 = -25300
    public static let errSecNotAvailable: Int32 = -25291
    public static let errSecMissingEntitlement: Int32 = -34018

    /// Updating an existing Keychain item must not rewrite accessibility.
    /// Rewriting `kSecAttrAccessible` on a `.userPresence` item fails with `errSecParam`.
    public static let updateRewritesAccessibility = false

    /// Fall back to a non-user-presence item only on simulator / missing-passcode errors.
    /// Arbitrary add failures must fail closed and keep access control in place.
    public static func shouldFallbackWithoutUserPresence(_ status: Int32) -> Bool {
        switch status {
        case errSecParam, errSecNotAvailable, errSecUnimplemented, errSecMissingEntitlement:
            return true
        default:
            return false
        }
    }

    public static func updateThenAdd(
        update: () -> Int32,
        add: () -> Int32
    ) throws {
        let updateStatus = update()
        if updateStatus == errSecSuccess {
            return
        }
        if updateStatus == errSecItemNotFound {
            let addStatus = add()
            guard addStatus == errSecSuccess else {
                throw KeychainSaveError.addFailed(addStatus)
            }
            return
        }
        throw KeychainSaveError.updateFailed(updateStatus)
    }
}
