import Foundation
@testable import UnboundCore

/// Encodes Steam's binary KeyValues format, so tests can build fixtures.
enum BinaryKVWriter {
    static func encode(_ object: BinaryKVObject) -> Data {
        var data = Data()
        write(object, into: &data)
        return data
    }

    private static func write(_ object: BinaryKVObject, into data: inout Data) {
        for (key, value) in object.entries {
            switch value {
            case .object(let o):
                data.append(0x00); cString(key, &data)
                write(o, into: &data)
            case .string(let s):
                data.append(0x01); cString(key, &data); cString(s, &data)
            case .int32(let v):
                data.append(0x02); cString(key, &data)
                withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) }
            case .float(let v):
                data.append(0x03); cString(key, &data)
                withUnsafeBytes(of: v.bitPattern.littleEndian) { data.append(contentsOf: $0) }
            case .uint64(let v):
                data.append(0x07); cString(key, &data)
                withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) }
            }
        }
        data.append(0x08)
    }

    private static func cString(_ s: String, _ data: inout Data) {
        data.append(contentsOf: Array(s.utf8))
        data.append(0)
    }
}
