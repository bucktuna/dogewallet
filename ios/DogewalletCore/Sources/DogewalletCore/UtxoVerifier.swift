import Foundation

public enum UtxoVerifier {
    public static func expectedP2PKHScript(account: WalletAccount) throws -> Data {
        try DogecoinAddress.p2pkhScript(hash160: Hashes.hash160(account.publicKeyCompressed))
    }

    public static func verifyReportedScript(_ utxo: UTXO, expectedScript: Data) throws {
        guard let reported = utxo.scriptPubKeyHex?.trimmingCharacters(in: .whitespacesAndNewlines), !reported.isEmpty else {
            return
        }
        let decoded: Data
        do {
            decoded = try Hex.decode(reported)
        } catch {
            throw WalletError.unverifiedUtxo("The API returned an invalid UTXO script.")
        }
        guard decoded == expectedScript else {
            throw WalletError.unverifiedUtxo("A UTXO script does not match this wallet.")
        }
    }

    public static func verify(utxo: UTXO, rawHex: String, expectedScript: Data) throws {
        try CoinSelection.validateUtxo(utxo)
        try verifyReportedScript(utxo, expectedScript: expectedScript)
        let parsed: ParsedTransaction
        do {
            parsed = try TransactionParser.parse(rawHex: rawHex)
        } catch {
            throw WalletError.unverifiedUtxo("A previous transaction could not be parsed.")
        }
        guard parsed.txid.lowercased() == utxo.txid.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else {
            throw WalletError.unverifiedUtxo("A previous transaction hash does not match the UTXO.")
        }
        guard utxo.vout >= 0, utxo.vout < parsed.outputs.count else {
            throw WalletError.unverifiedUtxo("A UTXO output index is out of range.")
        }
        let output = parsed.outputs[utxo.vout]
        guard output.valueKoinu == utxo.valueKoinu else {
            throw WalletError.unverifiedUtxo("A UTXO value does not match the previous transaction.")
        }
        guard output.scriptPubKey == expectedScript else {
            throw WalletError.unverifiedUtxo("A UTXO script does not match this wallet.")
        }
    }

    public static func verifySelected(
        _ utxos: [UTXO],
        expectedScript: Data,
        fetchRawHex: (String) async throws -> String
    ) async throws -> [String: String] {
        var cache: [String: String] = [:]
        for utxo in utxos {
            try verifyReportedScript(utxo, expectedScript: expectedScript)
            let key = utxo.txid.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let rawHex: String
            if let cached = cache[key] {
                rawHex = cached
            } else {
                do {
                    rawHex = try await fetchRawHex(key)
                } catch let error as WalletError {
                    throw error
                } catch {
                    throw WalletError.unverifiedUtxo("Could not fetch a previous transaction for verification.")
                }
                cache[key] = rawHex
            }
            try verify(utxo: utxo, rawHex: rawHex, expectedScript: expectedScript)
        }
        return cache
    }
}
