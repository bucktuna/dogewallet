import XCTest
@testable import DogewalletCore

final class SavedAddressBookTests: XCTestCase {
    private let mainA = DogecoinAddress.p2pkh(publicKeyCompressed: Data(repeating: 2, count: 33), network: .mainnet)
    private let mainB = DogecoinAddress.p2pkh(publicKeyCompressed: Data(repeating: 3, count: 33), network: .mainnet)
    private let testA = DogecoinAddress.p2pkh(publicKeyCompressed: Data(repeating: 2, count: 33), network: .testnet)

    func testRejectsInvalidAddressesAndBlankLabels() {
        XCTAssertThrowsError(try SavedAddressBook.upsert([], address: "not-an-address", label: "Dad", network: .mainnet))
        XCTAssertThrowsError(try SavedAddressBook.upsert([], address: mainA, label: "   ", network: .mainnet))
        XCTAssertThrowsError(try SavedAddressBook.upsert([], address: testA, label: "Dad", network: .mainnet))
    }

    func testTrimsAndCapsLabelsAtTwentyFourCharacters() throws {
        XCTAssertEqual(try SavedAddressBook.normalizeLabel("  Dad  "), "Dad")
        let longLabel = "ExchangeAccountLabelThatIsTooLong"
        XCTAssertEqual(try SavedAddressBook.normalizeLabel(longLabel).count, 24)
        XCTAssertEqual(try SavedAddressBook.normalizeLabel(longLabel), String(longLabel.prefix(24)))
    }

    func testResavingTheSameAddressUpdatesTheLabel() throws {
        let first = try SavedAddressBook.upsert([], address: "  \(mainA)  ", label: "Dad", network: .mainnet)
        let second = try SavedAddressBook.upsert(first, address: mainA, label: "Galaxy", network: .mainnet)
        XCTAssertEqual(second.count, 1)
        XCTAssertEqual(second.first?.label, "Galaxy")
        XCTAssertEqual(second.first?.address, mainA)
        let withOther = try SavedAddressBook.upsert(second, address: mainB, label: "Exchange", network: .mainnet)
        XCTAssertEqual(withOther.map(\.address), [mainA, mainB])
    }

    func testRemoveAndNetworkFilterStayLocalToTheBook() throws {
        let book = try SavedAddressBook.upsert(
            try SavedAddressBook.upsert([], address: mainA, label: "Dad", network: .mainnet),
            address: testA,
            label: "Faucet",
            network: .testnet
        )
        XCTAssertEqual(SavedAddressBook.forNetwork(book, network: .mainnet).map(\.label), ["Dad"])
        let removed = SavedAddressBook.remove(book, address: mainA, network: .mainnet)
        XCTAssertNil(SavedAddressBook.find(removed, address: mainA, network: .mainnet))
        XCTAssertEqual(SavedAddressBook.find(removed, address: testA, network: .testnet)?.label, "Faucet")
    }

    func testJSONRoundTripDropsInvalidEntriesAndDeduplicates() throws {
        let encoded = try SavedAddressBook.encode([
            SavedAddress(address: mainA, label: "Dad", network: .mainnet),
            SavedAddress(address: mainA, label: "Galaxy", network: .mainnet),
        ])
        let decoded = SavedAddressBook.decode(encoded)
        XCTAssertEqual(decoded.count, 1)
        XCTAssertEqual(decoded.first?.label, "Galaxy")
        XCTAssertTrue(SavedAddressBook.decode(Data("not-json".utf8)).isEmpty)
        XCTAssertTrue(SavedAddressBook.decode(Data(#"[{"address":"bad","label":"Dad","network":"mainnet"}]"#.utf8)).isEmpty)
    }
}
