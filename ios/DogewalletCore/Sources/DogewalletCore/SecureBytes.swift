import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Heap buffer that is never copy-on-write duplicated and is wiped on `wipe()` and `deinit`.
public final class SecureBytes {
    public let count: Int
    private let buffer: UnsafeMutableRawBufferPointer
    private var wiped = false

    public init(count: Int) {
        precondition(count >= 0)
        self.count = count
        self.buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: max(count, 1), alignment: MemoryLayout<UInt8>.alignment)
        zero()
    }

    public convenience init(copying data: Data) {
        self.init(count: data.count)
        guard count > 0, let destination = buffer.baseAddress else { return }
        data.withUnsafeBytes { source in
            if let base = source.baseAddress {
                destination.copyMemory(from: base, byteCount: count)
            }
        }
    }

    deinit {
        wipe()
        buffer.deallocate()
    }

    public func wipe() {
        zero()
        wiped = true
    }

    public var isZeroed: Bool {
        guard count > 0, let base = buffer.baseAddress else { return true }
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        for index in 0..<count {
            if bytes[index] != 0 { return false }
        }
        return true
    }

    public func copyData() -> Data {
        if wiped { return Data() }
        guard count > 0, let base = buffer.baseAddress else { return Data() }
        return Data(bytes: base, count: count)
    }

    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
        try body(UnsafeRawBufferPointer(start: buffer.baseAddress, count: wiped ? 0 : count))
    }

    private func zero() {
        guard count > 0, let base = buffer.baseAddress else { return }
        #if canImport(Darwin)
        _ = memset_s(base, count, 0, count)
        #else
        memset(base, 0, count)
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        var index = 0
        while index < count {
            bytes[index] = 0
            index += 1
        }
        #endif
    }
}

extension Data {
    mutating func wipe() {
        guard !isEmpty else { return }
        resetBytes(in: 0..<count)
        self = Data()
    }
}

extension HDKey {
    mutating func wipe() {
        privateKey.wipe()
        chainCode.wipe()
    }
}
