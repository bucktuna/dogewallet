import Foundation

public enum HTTPResponseLimit {
    public static let maxBytes = 2 * 1024 * 1024

    public static func requireContentLength(_ length: Int64, maxBytes: Int = maxBytes) throws {
        if length > Int64(maxBytes) {
            throw WalletError.network("HTTP response exceeds the 2 MiB limit.")
        }
    }

    public static func requireBody(_ data: Data, maxBytes: Int = maxBytes) throws {
        if data.count > maxBytes {
            throw WalletError.network("HTTP response exceeds the 2 MiB limit.")
        }
    }

    public static func append(_ chunk: Data, onto buffer: inout Data, maxBytes: Int = maxBytes) throws {
        if buffer.count + chunk.count > maxBytes {
            throw WalletError.network("HTTP response exceeds the 2 MiB limit.")
        }
        buffer.append(chunk)
    }
}
