import Foundation

public enum SettingValue: Codable, Hashable, Sendable {
    case text(String)
    case flag(Bool)

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let flag = try? container.decode(Bool.self) {
            self = .flag(flag)
        } else if let text = try? container.decode(String.self) {
            self = .text(text)
        } else if let whole = try? container.decode(Int.self) {
            self = .text(String(whole))
        } else if let number = try? container.decode(Double.self) {
            self = .text(String(number))
        } else if let list = try? container.decode([String].self) {
            self = .text(list.joined(separator: "\n"))
        } else {
            self = .text("")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .text(let text): try container.encode(text)
        case .flag(let flag): try container.encode(flag)
        }
    }

    public var text: String {
        switch self {
        case .text(let text): text
        case .flag(let flag): flag ? "true" : "false"
        }
    }

    public var isBlank: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public struct ResourceKind: Decodable, Identifiable, Hashable, Sendable {
    public struct Option: Decodable, Hashable, Sendable {
        public let value: String
        public let label: String
    }

    public struct Condition: Decodable, Hashable, Sendable {
        public let field: String
        public let values: [String]
    }

    public struct Field: Decodable, Identifiable, Hashable, Sendable {
        public let name: String
        public let label: String
        public let kind: String
        public let required: Bool
        public let secret: Bool
        public let value: String?
        public let help: String?
        public let placeholder: String?
        public let options: [Option]?
        public let shownWhen: [Condition]?
        public let asked: Bool?

        public var id: String { name }
        public var asks: Bool { asked ?? (required || secret || name == "username") }
        public var manyLines: Bool { ["list", "lines", "text"].contains(kind) }
    }

    public let type: String
    public let label: String
    public let blurb: String
    public let names: String
    public let delegated: Bool
    public let routable: Bool
    public let keyed: Bool?
    public let fields: [Field]

    public var id: String { type }

    public var isFolder: Bool { type == "filesystem" }

    public var asksForKey: Bool { keyed ?? ["s3", "repository"].contains(type) }

    public var onlyOnce: Bool { fields.isEmpty && !asksForKey }

    public func freeKey(besides taken: [String]) -> String? {
        guard keyed == nil else { return nil }
        guard taken.contains(type) else { return type }
        return (2...).lazy.map { "\(type)-\($0)" }.first { !taken.contains($0) }
    }

    public enum Step: Hashable, Sendable {
        case key
        case machine
        case field(String)
        case finish
    }

    public func steps(_ typed: [String: SettingValue], machines: Int) -> [Step] {
        (asksForKey ? [.key] : []) + (isFolder && machines > 1 ? [.machine] : [])
            + asked(typed).filter(\.asks).map { .field($0.name) } + [.finish]
    }

    public var gist: String {
        blurb.split(separator: ". ", maxSplits: 1).first.map { $0.hasSuffix(".") ? String($0) : "\($0)." } ?? blurb
    }

    public func seeded(from resource: Resource? = nil) -> [String: SettingValue] {
        Dictionary(uniqueKeysWithValues: fields.map { field in
            if resource?.heldCredentials.contains(field.name) == true { return (field.name, .text("")) }
            if let held = resource?.settings[field.name] { return (field.name, held) }
            if field.kind == "boolean" { return (field.name, .flag(field.value == "true")) }
            return (field.name, .text(field.value ?? ""))
        })
    }

    public func asked(_ typed: [String: SettingValue]) -> [Field] {
        fields.filter { field in
            (field.shownWhen ?? []).allSatisfy { $0.values.contains(typed[$0.field]?.text ?? "") }
        }
    }

    public func missing(_ typed: [String: SettingValue], kept: [String] = []) -> [Field] {
        asked(typed).filter { $0.required && !kept.contains($0.name) && typed[$0.name]?.isBlank != false }
    }

    public func answers(_ typed: [String: SettingValue]) -> [String: SettingValue] {
        let names = Set(asked(typed).map(\.name))
        return typed.filter { names.contains($0.key) }
    }
}

public struct LinkRequest: Decodable, Identifiable, Hashable, Sendable {
    public struct Line: Decodable, Identifiable, Hashable, Sendable {
        public let key: String
        public let says: String
        public let why: String?
        public let on: Bool
        public let possible: Bool

        public var id: String { key }
    }

    public let id: String
    public let code: String
    public let status: String
    public let hostname: String
    public let system: String?
    public let model: String?
    public let user: String?
    public let remoteIp: String?
    public let folders: [String]
    public let writable: [String]
    public let namedLike: String?
    public let plan: [Line]
    public let machine: Linked?

    public struct Linked: Decodable, Hashable, Sendable {
        public struct Machine: Decodable, Hashable, Sendable {
            public let connected: Bool
        }

        public let key: String
        public let machine: Machine?
    }

    public var connected: Bool { machine?.machine?.connected == true }

    public var waiting: Bool { status == "pending" }
}

extension Operations {
    public struct KindsResult: Decodable, Sendable {
        public let resourceTypes: [ResourceKind]
    }

    static func kinds(name: String, kind: String, field: String) -> Operation<Empty, KindsResult> {
        Operation(name: name, document: """
        query \(name) {
          resourceTypes {
            type label blurb names delegated routable \(kind)
            fields { name label kind required secret value help placeholder options { value label } shownWhen { field values } \(field) }
          }
        }
        """)
    }

    static let resourceKinds = kinds(name: "ResourceKinds", kind: "keyed", field: "asked")

    static let olderResourceKinds = kinds(name: "OlderResourceKinds", kind: "", field: "")

    public struct DiscoveredVariables: Encodable, Sendable {
        public var via: String

        public init(via: String) {
            self.via = via
        }
    }

    public struct DiscoveredResult: Decodable, Sendable {
        public struct Node: Decodable, Sendable {
            public struct Service: Decodable, Sendable {
                public let type: String
                public let address: String?
            }

            public let services: [Service]
        }

        public let discovered: [Node]

        public var folders: [String] {
            discovered.flatMap(\.services).filter { $0.type == "filesystem" }.compactMap(\.address)
        }
    }

    public static let discovered = Operation<DiscoveredVariables, DiscoveredResult>(name: "SharedFolders", document: """
    query SharedFolders($via: String!) { discovered(via: $via) { services { type address } } }
    """)

    public struct AttachVariables: Encodable, Sendable {
        public var type: String
        public var key: String?
        public var name: String?
        public var settings: [String: SettingValue]
        public var personal: Bool
        public var via: String?

        public init(type: String, key: String?, name: String?, settings: [String: SettingValue], personal: Bool, via: String?) {
            self.type = type
            self.key = key
            self.name = name
            self.settings = settings
            self.personal = personal
            self.via = via
        }
    }

    public struct Attached: Decodable, Sendable {
        public let resource: Resource
        public let checkError: String?
        public let connectUrl: String?
    }

    public struct AttachResult: Decodable, Sendable {
        public let attachResource: Attached
    }

    public static func attachResource(keyed: Bool) -> Operation<AttachVariables, AttachResult> {
        Operation(name: "AttachResource", document: """
        mutation AttachResource($type: String!\(keyed ? ", $key: String!" : ""), $name: String, $settings: JSON, $personal: Boolean, $via: String) {
          attachResource(input: { type: $type\(keyed ? ", key: $key" : ""), name: $name, settings: $settings, personal: $personal, via: $via }) {
            resource { \(resourceFields) } checkError connectUrl
          }
        }
        """)
    }

    public struct ChangeVariables: Encodable, Sendable {
        public var id: String
        public var name: String?
        public var settings: [String: SettingValue]
        public var via: String?

        public init(id: String, name: String?, settings: [String: SettingValue], via: String?) {
            self.id = id
            self.name = name
            self.settings = settings
            self.via = via
        }
    }

    public struct ChangedResource: Decodable, Sendable {
        public let resource: Resource
        public let checkError: String?
    }

    public struct ChangeResult: Decodable, Sendable {
        public let updateResource: ChangedResource
    }

    public static let updateResource = Operation<ChangeVariables, ChangeResult>(name: "UpdateResource", document: """
    mutation UpdateResource($id: ID!, $name: String, $settings: JSON, $via: String) {
      updateResource(input: { id: $id, name: $name, settings: $settings, via: $via }) { resource { \(resourceFields) } checkError }
    }
    """)

    public struct DeleteResult: Decodable, Sendable {
        public struct Payload: Decodable, Sendable {
            public let deleted: Bool
            public let places: Int
        }

        public let deleteResource: Payload
    }

    public static let deleteResource = Operation<ResourceVariables, DeleteResult>(name: "DeleteResource", document: """
    mutation DeleteResource($id: ID!) { deleteResource(input: { id: $id, archive: true }) { deleted places } }
    """)

    public struct IntervalVariables: Encodable, Sendable {
        public var id: String
        public var seconds: Int?

        public init(id: String, seconds: Int?) {
            self.id = id
            self.seconds = seconds
        }
    }

    public static let setSyncInterval = Operation<IntervalVariables, ResourceResult>(name: "SetSyncInterval", document: """
    mutation SetSyncInterval($id: ID!, $seconds: Int) {
      setSyncInterval(input: { id: $id, seconds: $seconds }) { resource { \(resourceFields) } }
    }
    """)

    public static let setDefaultLargeFiles = Operation<ResourceVariables, ResourceResult>(name: "SetDefaultLargeFiles", document: """
    mutation SetDefaultLargeFiles($id: ID!) { setDefaultLargeFiles(input: { id: $id }) { resource { \(resourceFields) } } }
    """)

    public struct FolderVariables: Encodable, Sendable {
        public var id: String
        public var on: Bool

        public init(id: String, on: Bool) {
            self.id = id
            self.on = on
        }
    }

    public static let setFolderWritable = Operation<FolderVariables, ResourceResult>(name: "SetFolderWritable", document: """
    mutation SetFolderWritable($id: ID!, $on: Boolean!) {
      setFolderWritable(input: { id: $id, writable: $on }) { resource { \(resourceFields) } }
    }
    """)

    public static let setFolderForEveryone = Operation<FolderVariables, ResourceResult>(name: "SetFolderForEveryone", document: """
    mutation SetFolderForEveryone($id: ID!, $on: Boolean!) {
      setFolderForEveryone(input: { id: $id, everyone: $on }) { resource { \(resourceFields) } }
    }
    """)

    static let linkFields = """
    id code status hostname system model user remoteIp folders writable namedLike plan { key says why on possible }
    machine { key machine { connected } }
    """

    public struct LinkRequestsResult: Decodable, Sendable {
        public let linkRequests: [LinkRequest]
    }

    public static let linkRequests = Operation<Empty, LinkRequestsResult>(name: "LinkRequests", document: """
    query LinkRequests { linkRequests { \(linkFields) } }
    """)

    public struct ApproveVariables: Encodable, Sendable {
        public var id: String
        public var off: [String]
        public var code: String?

        public init(id: String, off: [String], code: String? = nil) {
            self.id = id
            self.off = off
            self.code = code
        }
    }

    public struct DenyVariables: Encodable, Sendable {
        public var id: String
        public var code: String?

        public init(id: String, code: String? = nil) {
            self.id = id
            self.code = code
        }
    }

    public struct Decided: Decodable, Sendable {
        let payload: FirstPayload<Held>

        struct Held: Decodable, Sendable {
            let request: LinkRequest
        }

        public var request: LinkRequest { payload.inner.request }

        public init(from decoder: Decoder) throws {
            payload = try FirstPayload(from: decoder)
        }
    }

    public static let approveLink = Operation<ApproveVariables, Decided>(name: "ApproveLinkRequest", document: """
    mutation ApproveLinkRequest($id: ID!, $off: [String!], $code: String) {
      approveLinkRequest(input: { id: $id, off: $off, code: $code }) { request { \(linkFields) } }
    }
    """)

    public static let denyLink = Operation<DenyVariables, Decided>(name: "DenyLinkRequest", document: """
    mutation DenyLinkRequest($id: ID!, $code: String) { denyLinkRequest(input: { id: $id, code: $code }) { request { \(linkFields) } } }
    """)
}

extension Connection {
    public func resourceKinds() async throws -> [ResourceKind] {
        do {
            return try await run(Operations.resourceKinds, Empty()).resourceTypes
        } catch XixoError.graphQL {
            return try await run(Operations.olderResourceKinds, Empty()).resourceTypes
        }
    }
}
