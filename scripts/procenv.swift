// Prints a process's arguments and environment using sysctl(KERN_PROCARGS2).
// Diagnostic helper for Unbound: `swift scripts/procenv.swift <pid>`.
import Darwin

guard CommandLine.arguments.count == 2, let pid = Int32(CommandLine.arguments[1]) else {
    print("usage: swift scripts/procenv.swift <pid>")
    exit(2)
}

var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
var size = 0
guard sysctl(&mib, 3, nil, &size, nil, 0) == 0 else {
    print("sysctl size failed: \(String(cString: strerror(errno)))")
    exit(1)
}
var buffer = [UInt8](repeating: 0, count: size)
guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else {
    print("sysctl read failed: \(String(cString: strerror(errno)))")
    exit(1)
}

let argc = buffer.withUnsafeBytes { $0.load(as: Int32.self) }
var i = MemoryLayout<Int32>.size
func nextString() -> String? {
    while i < size, buffer[i] == 0 { i += 1 }
    guard i < size else { return nil }
    let start = i
    while i < size, buffer[i] != 0 { i += 1 }
    return String(decoding: buffer[start..<i], as: UTF8.self)
}

print("exec: \(nextString() ?? "?")")
for n in 0..<argc { print("arg[\(n)]: \(nextString() ?? "?")") }
print("--- environment ---")
// Environment strings follow the arguments; an empty string ends them.
i += 1
while i < size, buffer[i] != 0 {
    let start = i
    while i < size, buffer[i] != 0 { i += 1 }
    print(String(decoding: buffer[start..<i], as: UTF8.self))
    i += 1
}
