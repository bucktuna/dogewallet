import Foundation

public enum KeychainSaveError: Error, Equatable {
    case updateFailed(Int32)
    case addFailed(Int32)
}

/// Update-then-add Keychain write. Never deletes an existing item if save fails.
public enum KeychainSave {
    public static let errSecSuccess: Int32 = 0
    public static let errSecItemNotFound: Int32 = -25300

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
