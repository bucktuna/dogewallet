import Foundation

public enum Hashes {
    public static func sha256(_ data: Data) -> Data {
        SHA2.sha256(data)
    }

    public static func hash256(_ data: Data) -> Data {
        sha256(sha256(data))
    }

    public static func hash160(_ data: Data) -> Data {
        RIPEMD160.hash(sha256(data))
    }

    public static func hmacSHA512(key: Data, data: Data) -> Data {
        SHA2.hmacSHA512(key: key, data: data)
    }

    public static func pbkdf2HMACSHA512(password: Data, salt: Data, iterations: Int, dkLen: Int) -> Data {
        var output = Data()
        var block: UInt32 = 1
        while output.count < dkLen {
            var blockSalt = salt
            blockSalt.append(UInt8((block >> 24) & 0xff))
            blockSalt.append(UInt8((block >> 16) & 0xff))
            blockSalt.append(UInt8((block >> 8) & 0xff))
            blockSalt.append(UInt8(block & 0xff))
            var u = hmacSHA512(key: password, data: blockSalt)
            var t = u
            if iterations > 1 {
                for _ in 1..<iterations {
                    u = hmacSHA512(key: password, data: u)
                    for i in 0..<t.count {
                        t[i] ^= u[i]
                    }
                }
            }
            output.append(t)
            block += 1
        }
        return output.prefix(dkLen)
    }
}
