import XCTest
@testable import DogewalletCore

final class UneconomicalUtxoTests: XCTestCase {
    func testSendMaxSkipsDustUtxosAndKeepsEconomicalOnes() throws {
        let cost = CoinSelection.marginalP2PKHInputCostKoinu
        XCTAssertEqual(cost, 1_480_000)

        let economical = UTXO(txid: String(repeating: "aa", count: 32), vout: 0, valueKoinu: 3_000_000_000)
        let justEconomical = UTXO(txid: String(repeating: "bb", count: 32), vout: 1, valueKoinu: cost + 1)
        let atThreshold = UTXO(txid: String(repeating: "cc", count: 32), vout: 0, valueKoinu: cost)
        let dust = UTXO(txid: String(repeating: "dd", count: 32), vout: 0, valueKoinu: 100_000)

        let filtered = try CoinSelection.plan(
            utxos: [economical, justEconomical, atThreshold, dust],
            amountKoinu: nil,
            sendMax: true
        )
        XCTAssertEqual(Set(filtered.selected.map(\.txid)), Set([economical.txid, justEconomical.txid]))
        XCTAssertFalse(filtered.selected.contains(where: { $0.valueKoinu <= cost }))

        let sweptFee = try Amount.estimateFee(inputCount: 4, outputCount: 1)
        let sweptPayout = 3_000_000_000 + (cost + 1) + cost + 100_000 - sweptFee
        XCTAssertGreaterThan(filtered.amountKoinu, sweptPayout)
    }

    func testSendMaxWithOnlyDustUtxosFailsInsufficientFunds() {
        let dustOnly = [
            UTXO(txid: String(repeating: "11", count: 32), vout: 0, valueKoinu: 100_000),
            UTXO(txid: String(repeating: "22", count: 32), vout: 1, valueKoinu: CoinSelection.marginalP2PKHInputCostKoinu),
        ]
        XCTAssertThrowsError(try CoinSelection.plan(utxos: dustOnly, amountKoinu: nil, sendMax: true)) { error in
            XCTAssertEqual(error as? WalletError, .insufficientFunds)
        }
    }
}
