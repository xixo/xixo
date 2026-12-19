import Foundation

public struct CrashTree: Decodable, Sendable {
    struct Frame: Decodable, Sendable {
        let binaryName: String?
        let binaryUUID: String?
        let offsetIntoBinaryTextSegment: UInt64?
        let subFrames: [Frame]?
    }

    struct Stack: Decodable, Sendable {
        let threadAttributed: Bool?
        let callStackRootFrames: [Frame]
    }

    let callStacks: [Stack]

    public static func frames(in json: Data, app: String) -> [AppReport.Frame] {
        guard let tree = try? JSONDecoder().decode(CrashTree.self, from: json),
              let stack = tree.callStacks.first(where: { $0.threadAttributed == true }) ?? tree.callStacks.first
        else { return [] }

        var found: [AppReport.Frame] = []
        var next = stack.callStackRootFrames.first
        while let frame = next {
            let binary = frame.binaryName ?? "unknown"
            let ours = binary == app || binary == "\(app).debug.dylib"
            let file = ours ? "ios/\(binary)/\(frame.binaryUUID ?? "unknown")" : binary
            found.append(.init(file: file, function: "0x" + String(frame.offsetIntoBinaryTextSegment ?? 0, radix: 16)))
            next = frame.subFrames?.first
        }

        let first = found.firstIndex { $0.file.hasPrefix("ios/") } ?? 0
        return Array(found.dropFirst(max(min(first - 3, found.count - 20), 0)).prefix(20))
    }

    static let signals: [Int: String] = [4: "SIGILL", 5: "SIGTRAP", 6: "SIGABRT", 8: "SIGFPE", 9: "SIGKILL", 10: "SIGBUS", 11: "SIGSEGV"]

    public static func name(signal: Int?) -> String {
        "Crash." + (signal.flatMap { signals[$0] } ?? "Unknown")
    }
}
