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

        public var id: String { name }
        public var manyLines: Bool { ["list", "lines", "text"].contains(kind) }
    }

    public let type: String
    public let label: String
    public let blurb: String
    public let names: String
    public let delegated: Bool
    public let routable: Bool
    public let fields: [Field]

    public var id: String { type }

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

    public var waiting: Bool { status == "pending" }
}

extension Operations {
    public struct KindsResult: Decodable, Sendable {
        public let resourceTypes: [ResourceKind]
    }

    public static let resourceKinds = Operation<Empty, KindsResult>(name: "ResourceKinds", document: """
    query ResourceKinds {
      resourceTypes {
        type label blurb names delegated routable
        fields { name label kind required secret value help placeholder options { value label } shownWhen { field values } }
      }
    }
    """)

    public struct AttachVariables: Encodable, Sendable {
        public var type: String
        public var key: String
        public var name: String?
        public var settings: [String: SettingValue]
        public var personal: Bool
        public var via: String?

        public init(type: String, key: String, name: String?, settings: [String: SettingValue], personal: Bool, via: String?) {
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

    public static let attachResource = Operation<AttachVariables, AttachResult>(name: "AttachResource", document: """
    mutation AttachResource($type: String!, $key: String!, $name: String, $settings: JSON, $personal: Boolean, $via: String) {
      attachResource(input: { type: $type, key: $key, name: $name, settings: $settings, personal: $personal, via: $via }) {
        resource { \(resourceFields) } checkError connectUrl
      }
    }
    """)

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
    mutation DeleteResource($id: ID!) { deleteResource(input: { id: $id }) { deleted places } }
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

        public init(id: String, off: [String]) {
            self.id = id
            self.off = off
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
    mutation ApproveLinkRequest($id: ID!, $off: [String!]) {
      approveLinkRequest(input: { id: $id, off: $off }) { request { \(linkFields) } }
    }
    """)

    public static let denyLink = Operation<ResourceVariables, Decided>(name: "DenyLinkRequest", document: """
    mutation DenyLinkRequest($id: ID!) { denyLinkRequest(input: { id: $id }) { request { \(linkFields) } } }
    """)
}
