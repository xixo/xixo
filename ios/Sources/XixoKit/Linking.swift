import Foundation

public struct LinkUp: Decodable, Hashable, Sendable {
    public static let names = ["darwin": "Mac", "linux": "Linux"]

    public let xixo: String
    public let systems: [String]

    public init(xixo: String, systems: [String]) {
        self.xixo = xixo
        self.systems = systems
    }

    public var offered: [String] {
        ["darwin", "linux"].filter(systems.contains)
    }

    public static func folders(for system: String) -> String {
        system == "darwin" ? "~/Documents ~/Desktop" : ""
    }

    public func command(sharing folders: String) -> String {
        let piped = "curl -fsSL \(xixo)/link.sh | sh"
        let shared = Self.read(folders).map(Self.argument)
        return shared.isEmpty ? piped : "\(piped) -s -- \(shared.joined(separator: " "))"
    }

    static func read(_ folders: String) -> [String] {
        let straight = folders.map { "\u{2018}\u{2019}".contains($0) ? "'" : "\u{201C}\u{201D}".contains($0) ? "\"" : $0 }
        return String(straight).matches(of: /'([^']*)'|"([^"]*)"|(\S+)/)
            .compactMap { ($0.output.1 ?? $0.output.2 ?? $0.output.3).map(String.init) }
            .filter { !$0.isEmpty }
    }

    public static let voiceMemos = "~/Library/Group Containers/group.com.apple.VoiceMemos.shared/Recordings"

    public static func keepsVoiceMemos(_ folders: String) -> Bool {
        read(folders).contains(voiceMemos)
    }

    public static func voiceMemos(_ keep: Bool, in folders: String) -> String {
        let others = read(folders).filter { $0 != voiceMemos }
        return (others + (keep ? [voiceMemos] : []))
            .map { $0.contains(where: \.isWhitespace) ? "\"\($0)\"" : $0 }
            .joined(separator: " ")
    }

    public static let keepMessages = "keep:messages"
    public static let keepCalls = "keep:calls"

    public static func keeps(_ kept: String, in folders: String) -> Bool {
        read(folders).contains(kept)
    }

    public static func keep(_ kept: String, _ on: Bool, in folders: String) -> String {
        let others = read(folders).filter { $0 != kept }
        return (others + (on ? [kept] : []))
            .map { $0.contains(where: \.isWhitespace) ? "\"\($0)\"" : $0 }
            .joined(separator: " ")
    }

    static func argument(_ folder: String) -> String {
        if folder == "~" || plain(folder) { return folder }
        if folder.hasPrefix("~/") {
            let rest = String(folder.dropFirst(2))
            return plain(rest) ? folder : "~/\(quoted(rest))"
        }
        return quoted(folder)
    }

    private static func plain(_ text: String) -> Bool {
        text.wholeMatch(of: /[A-Za-z0-9_.\/:@%+=,-]+/) != nil
    }

    private static func quoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

public struct BuiltIn: Decodable, Identifiable, Hashable, Sendable {
    public let key: String
    public let name: String
    public let does: String
    public let sends: String
    public let state: String
    public let checkError: String?
    public let resourceId: String?

    public var id: String { key }
    public var on: Bool { state != "off" }
    public var failing: Bool { state == "failing" }
}

public struct ResourceGroup: Identifiable, Hashable, Sendable {
    public static let local = "local"

    public let machine: Resource?
    public let rows: [Resource]

    public var id: String { machine?.id ?? Self.local }
    public var isServer: Bool { machine == nil || machine?.key == Self.local }
    public var name: String { isServer ? "xixo server" : machine!.shown }

    public func title(of resource: Resource) -> String {
        guard let machine else { return resource.shown }
        let ending = " on \(machine.shown)".lowercased()
        let shown = resource.shown
        guard shown.lowercased().hasSuffix(ending), shown.count > ending.count else { return shown }
        return String(shown.dropLast(ending.count))
    }

    public static func grouped(_ resources: [Resource], builtIn: [BuiltIn] = []) -> [ResourceGroup] {
        let tools = Set(builtIn.compactMap(\.resourceId))
        let machines = resources.filter(\.isMachine).sorted { first, second in
            func rank(_ machine: Resource) -> Int { machine.key == local ? 0 : machine.machine?.connected == true ? 1 : 2 }
            if rank(first) != rank(second) { return rank(first) < rank(second) }
            return first.shown.localizedCaseInsensitiveCompare(second.shown) == .orderedAscending
        }
        let held = Set(machines.map(\.id))
        let rows = resources.filter { !$0.isMachine && !tools.contains($0.id) }
            .sorted { $0.shown.localizedCaseInsensitiveCompare($1.shown) == .orderedAscending }
        let elsewhere = rows.filter { row in row.machineId.map { !held.contains($0) } ?? true }
        let known = machines.contains { $0.key == local }
        var groups = machines.map { machine in
            ResourceGroup(machine: machine, rows: rows.filter { $0.machineId == machine.id } + (machine.key == local ? elsewhere : []))
        }
        if !known && !elsewhere.isEmpty { groups.insert(ResourceGroup(machine: nil, rows: elsewhere), at: 0) }
        return groups
    }
}

extension Operations {
    public struct BuiltInsResult: Decodable, Sendable {
        public struct Setup: Decodable, Sendable {
            public let defaults: [BuiltIn]
            public let maySwitchDefaults: Bool
        }

        public let setup: Setup
    }

    static let builtInFields = "key name does sends state checkError resourceId"

    public static let builtIns = Operation<Empty, BuiltInsResult>(name: "BuiltIns", document: """
    query BuiltIns { setup { maySwitchDefaults defaults { \(builtInFields) } } }
    """)

    public struct SwitchVariables: Encodable, Sendable {
        public var key: String
        public var on: Bool

        public init(key: String, on: Bool) {
            self.key = key
            self.on = on
        }
    }

    public struct SwitchResult: Decodable, Sendable {
        public struct Payload: Decodable, Sendable {
            public let `default`: BuiltIn
        }

        public let switchDefault: Payload
    }

    public static let switchBuiltIn = Operation<SwitchVariables, SwitchResult>(name: "SwitchBuiltIn", document: """
    mutation SwitchBuiltIn($key: String!, $on: Boolean!) {
      switchDefault(input: { key: $key, on: $on }) { default { \(builtInFields) } }
    }
    """)

    public struct PlanVariables: Encodable, Sendable {
        public var id: String
        public var key: String
        public var on: Bool

        public init(id: String, key: String, on: Bool) {
            self.id = id
            self.key = key
            self.on = on
        }
    }

    public static let setMachinePlan = Operation<PlanVariables, ResourceResult>(name: "SetMachinePlan", document: """
    mutation SetMachinePlan($id: ID!, $key: String!, $on: Boolean!) {
      setMachinePlan(input: { id: $id, key: $key, on: $on }) { resource { \(resourceFields) } }
    }
    """)
}
