import Foundation

/// Steam's text KeyValues format (`.vdf`, `.acf`). Lookups ignore case, as Steam does.
public struct VDFObject: Sendable, Equatable {
    public var entries: [VDFEntry]

    public init(entries: [VDFEntry] = []) {
        self.entries = entries
    }

    /// The first entry whose key matches, ignoring case.
    public subscript(key: String) -> VDFValue? {
        entries.first { $0.key.caseInsensitiveCompare(key) == .orderedSame }?.value
    }

    public func string(_ key: String) -> String? {
        if case .string(let s) = self[key] { s } else { nil }
    }

    public func object(_ key: String) -> VDFObject? {
        if case .object(let o) = self[key] { o } else { nil }
    }

    public func object(at path: [String]) -> VDFObject? {
        path.reduce(Optional(self)) { $0?.object($1) }
    }
}

public struct VDFEntry: Sendable, Equatable {
    public var key: String
    public var value: VDFValue

    public init(key: String, value: VDFValue) {
        self.key = key
        self.value = value
    }
}

public indirect enum VDFValue: Sendable, Equatable {
    case string(String)
    case object(VDFObject)
}

public enum VDFError: Error, Equatable {
    case unexpectedEnd
    case unexpectedToken(line: Int)
}

public enum VDF {
    public static func parse(_ text: String) throws(VDFError) -> VDFObject {
        var parser = Parser(text)
        return try parser.object(topLevel: true)
    }

    private enum Token: Equatable {
        case text(String)
        case open
        case close
        case conditional
    }

    private struct Parser {
        private let chars: [Character]
        private var i = 0
        private var line = 1

        init(_ text: String) {
            chars = Array(text)
        }

        mutating func object(topLevel: Bool) throws(VDFError) -> VDFObject {
            var result = VDFObject()
            while true {
                guard let token = try next() else {
                    if topLevel { return result }
                    throw .unexpectedEnd
                }
                switch token {
                case .close:
                    if topLevel { throw .unexpectedToken(line: line) }
                    return result
                case .open, .conditional:
                    throw .unexpectedToken(line: line)
                case .text(let key):
                    guard let valueToken = try next() else { throw .unexpectedEnd }
                    switch valueToken {
                    case .text(let s):
                        result.entries.append(VDFEntry(key: key, value: .string(s)))
                        skipConditional()
                    case .open:
                        result.entries.append(VDFEntry(key: key, value: .object(try object(topLevel: false))))
                        skipConditional()
                    case .close, .conditional:
                        throw .unexpectedToken(line: line)
                    }
                }
            }
        }

        /// Drops a `[$PLATFORM]` condition that may follow a value.
        private mutating func skipConditional() {
            let saved = (i, line)
            skipSpaceAndComments()
            if i < chars.count, chars[i] == "[" {
                while i < chars.count, chars[i] != "]", chars[i] != "\n" { i += 1 }
                if i < chars.count, chars[i] == "]" { i += 1; return }
            }
            (i, line) = saved
        }

        private mutating func skipSpaceAndComments() {
            while i < chars.count {
                let c = chars[i]
                if c == "\n" { line += 1; i += 1 }
                else if c.isWhitespace { i += 1 }
                else if c == "/", i + 1 < chars.count, chars[i + 1] == "/" {
                    while i < chars.count, chars[i] != "\n" { i += 1 }
                } else { break }
            }
        }

        private mutating func next() throws(VDFError) -> Token? {
            skipSpaceAndComments()
            guard i < chars.count else { return nil }
            let c = chars[i]
            switch c {
            case "{": i += 1; return .open
            case "}": i += 1; return .close
            case "[":
                while i < chars.count, chars[i] != "]" { i += 1 }
                guard i < chars.count else { throw .unexpectedEnd }
                i += 1
                return .conditional
            case "\"":
                i += 1
                var s = ""
                while i < chars.count, chars[i] != "\"" {
                    if chars[i] == "\\", i + 1 < chars.count {
                        i += 1
                        switch chars[i] {
                        case "n": s.append("\n")
                        case "t": s.append("\t")
                        default: s.append(chars[i])
                        }
                    } else {
                        if chars[i] == "\n" { line += 1 }
                        s.append(chars[i])
                    }
                    i += 1
                }
                guard i < chars.count else { throw .unexpectedEnd }
                i += 1
                return .text(s)
            default:
                var s = ""
                while i < chars.count, !chars[i].isWhitespace, !"{}\"".contains(chars[i]) {
                    s.append(chars[i]); i += 1
                }
                return .text(s)
            }
        }
    }
}
