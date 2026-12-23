import Foundation
import DogewalletCore

enum SavedAddressStore {
    private static let key = "savedAddresses"

    static func load() -> [SavedAddress] {
        SavedAddressBook.decode(UserDefaults.standard.data(forKey: key))
    }

    static func save(_ entries: [SavedAddress]) throws {
        UserDefaults.standard.set(try SavedAddressBook.encode(entries), forKey: key)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
