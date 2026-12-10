import Foundation

/// Steam's binary KeyValues format (`UserGameStatsSchema_*.bin`, `UserGameStats_*.bin`).
/// Lookups ignore case, as Steam does.
public indirect enum BinaryKVValue: Sendable, Equatable {
    case object(BinaryKVObject)
    case string(String)
    case int32(Int32)
    case float(Float)
    case uint64(UInt64)
}

public struct BinaryKVObject: Sendable, Equatable {
    public var entries: [(key: String, value: BinaryKVValue)]

    public init(entries: [(key: String, value: BinaryKVValue)] = []) {
        self.entries = entries
    }

    public static func == (lhs: BinaryKVObject, rhs: BinaryKVObject) -> Bool {
        lhs.entries.count == rhs.entries.count
            && zip(lhs.entries, rhs.entries).allSatisfy { $0.key == $1.key && $0.value == $1.value }
    }

    /// The first entry whose key matches, ignoring case.
    public subscript(key: String) -> BinaryKVValue? {
        entries.first { $0.key.caseInsensitiveCompare(key) == .orderedSame }?.value
    }

    public func object(_ key: String) -> BinaryKVObject? {
        if case .object(let o) = self[key] { o } else { nil }
    }

    public func string(_ key: String) -> String? {
        if case .string(let s) = self[key] { s } else { nil }
    }

    /// An `int32` or `uint64` value as `Int`.
    public func int(_ key: String) -> Int? {
        switch self[key] {
        case .int32(let v): Int(v)
        case .uint64(let v): Int(exactly: v)
        default: nil
        }
    }
}

public enum BinaryKVError: Error, Equatable {
    case truncated
    case unknownType(UInt8)
}

public enum BinaryKV {
    /// Reads entries up to the first end marker (`0x08`).
    public static func parse(_ data: Data) throws(BinaryKVError) -> BinaryKVObject {
        try data.withUnsafeBytes { buffer throws(BinaryKVError) in
            var reader = Reader(bytes: buffer)
            return try reader.object()
        }
    }

    private struct Reader {
        let bytes: UnsafeRawBufferPointer
        var i = 0

        init(bytes: UnsafeRawBufferPointer) {
            self.bytes = bytes
        }

        mutating func object() throws(BinaryKVError) -> BinaryKVObject {
            var result = BinaryKVObject()
            while true {
                let type = try byte()
                if type == 0x08 { return result }
                let key = try cString()
                let value: BinaryKVValue
                switch type {
                case 0x00: value = .object(try object())
                case 0x01: value = .string(try cString())
                case 0x02: value = .int32(Int32(bitPattern: try fixed(UInt32.self)))
                case 0x03: value = .float(Float(bitPattern: try fixed(UInt32.self)))
                case 0x07: value = .uint64(try fixed(UInt64.self))
                default: throw .unknownType(type)
                }
                result.entries.append((key, value))
            }
        }

        private mutating func byte() throws(BinaryKVError) -> UInt8 {
            guard i < bytes.count else { throw .truncated }
            defer { i += 1 }
            return bytes[i]
        }

        private mutating func cString() throws(BinaryKVError) -> String {
            var end = i
            while end < bytes.count, bytes[end] != 0 { end += 1 }
            guard end < bytes.count else { throw .truncated }
            defer { i = end + 1 }
            return String(decoding: UnsafeRawBufferPointer(rebasing: bytes[i..<end]), as: UTF8.self)
        }

        private mutating func fixed<T: FixedWidthInteger>(_: T.Type) throws(BinaryKVError) -> T {
            let size = MemoryLayout<T>.size
            guard i + size <= bytes.count else { throw .truncated }
            defer { i += size }
            return T(littleEndian: bytes.loadUnaligned(fromByteOffset: i, as: T.self))
        }
    }
}
