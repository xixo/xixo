import Foundation

public struct Resource: Decodable, Identifiable, Hashable, Sendable {
    public struct Machine: Decodable, Hashable, Sendable {
        public let hostname: String?
        public let system: String?
        public let model: String?
        public let kind: String?
        public let version: String?
        public let release: String?
        public let current: Bool?
        public let updates: Bool
        public let updateState: String
        public let connected: Bool
        public let seenAt: Date?
        public let folders: [String]
        public let writable: [String]
        public let plan: [LinkRequest.Line]?
    }

    public let id: String
    public let type: String
    public let key: String
    public let name: String?
    public let itemsCount: Int
    public let defaultStorage: Bool
    public let defaultInference: Bool
    public let syncInterval: Int?
    public let nextSyncAt: Date?
    public let syncedAt: Date?
    public let syncing: Bool
    public let syncable: Bool
    public let checkedAt: Date?
    public let checkError: String?
    public let healthy: Bool
    public let checking: Bool
    public let offline: Bool
    public let offlineHost: String?
    public let needsConnect: Bool
    public let manageable: Bool
    public let changeable: Bool
    public let personal: Bool
    public let archivedAt: Date?
    public let machineId: String?
    public let machine: Machine?
    public let capabilities: [String]
    public let defaultLargeFiles: Bool
    public let locked: Bool?
    public let byteLimit: String?
    public let usedBytes: String?
    public let forOperators: Bool
    public let movable: Bool
    public let copyable: Bool
    public let via: String?
    public let connectUrl: String?
    public let settings: [String: SettingValue]
    public let heldCredentials: [String]

    public var stores: Bool { capabilities.contains("storage") }
    public var isLocked: Bool { locked == true }

    public var usage: String? {
        guard let limit = byteLimit.flatMap(Int64.init) else { return nil }

        let used = usedBytes.flatMap(Int64.init) ?? 0
        let shown = { (bytes: Int64) in ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }

        return "\(shown(used)) of \(shown(limit))"
    }
    public var infers: Bool { capabilities.contains("inference") }
    public var sharedFolder: Bool { type == "filesystem" && (movable || copyable) }

    public func removable(among machines: [Resource]) -> Bool {
        if isLocked { return false }
        if isMachine { return key != ResourceGroup.local }
        guard !archived, type == "filesystem", case .text(let folder)? = settings["folder"] else { return true }
        return !machines.contains { $0.id == machineId && $0.machine?.folders.contains(folder) == true }
    }

    public var removalNote: String {
        if isMachine { return "xixo link on it stops, and the folders it shares leave xixo. Nothing on the machine is deleted." }
        if type == "repository" { return "The repository and its files are deleted. Clone it first to keep a copy. This cannot be undone." }
        if type == "database" { return "Its files live in xixo and are deleted with it. This cannot be undone." }
        return "Items found only here leave xixo. The files themselves are not touched."
    }

    public var shown: String {
        name?.isEmpty == false ? name! : key
    }

    public var archived: Bool {
        archivedAt != nil
    }

    public var isMachine: Bool {
        machine != nil
    }

    public var trouble: String? {
        trouble(at: .now)
    }

    public func trouble(at now: Date, locale: Locale = .autoupdatingCurrent) -> String? {
        if needsConnect { return "Needs connecting" }
        if offline { return offlineHost.map { "\($0) is offline" } ?? "Offline" }
        if let machine, !machine.connected { return absence(of: machine, at: now, locale: locale) }
        if let checkError, !checkError.isEmpty { return Self.plain(checkError) }
        return nil
    }

    private func absence(of machine: Machine, at now: Date, locale: Locale) -> String {
        if let checkError, Self.unlinked.contains(where: { checkError.contains($0.0) }) {
            return Self.plain(checkError)
        }
        guard let seen = machine.seenAt else { return "Not connected yet" }

        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.dateTimeStyle = .named
        return "Not connected · last seen \(formatter.localizedString(for: min(seen, now), relativeTo: now))"
    }

    private static let unlinked: [(String, String)] = [
        ("link beside the server has not enrolled yet", "xixo link on this server hasn't connected yet"),
        ("the machine is not linked", "The machine isn't linked. Run the link-up command on it again"),
    ]

    private static let plainErrors: [(String, String)] = unlinked + [
        ("link has never connected", "The machine hasn't connected yet"),
        ("link was last heard from", "The machine isn't connected"),
        ("not connected to masks", "This xixo isn't connected to masks"),
    ]

    public static func plain(_ error: String) -> String {
        plainErrors.first { error.contains($0.0) }?.1 ?? "It didn't answer when xixo last checked"
    }
}

public struct Setting: Decodable, Identifiable, Hashable, Sendable {
    public let key: String
    public let level: String
    public let value: String?
    public let defaultValue: String?
    public let allowed: [String]
    public let label: String
    public let note: String?
    public let unit: String?

    public var id: String { key }

    public var chosen: String {
        value ?? defaultValue ?? allowed.first ?? ""
    }

    public static let catalogView = "catalog_view"

    public static func catalogView(grid: Bool) -> String { grid ? "cards" : "list" }

    public var showsGrid: Bool? {
        guard key == Self.catalogView, let value else { return nil }
        return value == Self.catalogView(grid: true)
    }

    public func shown(_ option: String) -> String {
        guard let unit, !unit.isEmpty else { return option.capitalized }
        return unit == "%" ? "\(option)%" : "\(option) \(unit)"
    }
}

public struct ServerBuild: Decodable, Sendable, Equatable {
    public struct Check: Decodable, Sendable, Equatable, Identifiable {
        public let key: String
        public let ok: Bool
        public let says: String

        public var id: String { key }
    }

    public struct Checked: Decodable, Sendable, Equatable {
        public let version: String
        public let finishedAt: String?
        public let checks: [Check]

        public var failed: [Check] { checks.filter { !$0.ok } }
    }

    public let version: String?
    public let migrationNote: String?
    public let checkedAfterUpdate: Checked?
}

struct FirstPayload<Inner: Decodable & Sendable>: Decodable, Sendable {
    struct Key: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    let inner: Inner

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        guard let key = container.allKeys.first else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "an empty payload"))
        }
        inner = try container.decode(Inner.self, forKey: key)
    }
}

extension Operations {
    static let resourceFields = """
    id type key name itemsCount defaultStorage defaultInference syncInterval nextSyncAt syncedAt syncing syncable
    checkedAt checkError healthy checking offline offlineHost needsConnect manageable changeable personal archivedAt machineId
    capabilities defaultLargeFiles locked byteLimit usedBytes forOperators movable copyable via connectUrl settings heldCredentials
    machine { hostname system model kind version release current updates updateState connected seenAt folders writable plan { key says why on possible } }
    """

    public struct ResourcesVariables: Encodable, Sendable {
        public var archived: Bool?

        public init(archived: Bool? = nil) {
            self.archived = archived
        }
    }

    public struct ResourcesResult: Decodable, Sendable {
        public let administrator: Bool
        public let linkUp: LinkUp?
        public let resources: [Resource]
    }

    public static let resources = Operation<ResourcesVariables, ResourcesResult>(name: "ResourceList", document: """
    query ResourceList($archived: Boolean) {
      administrator
      linkUp { xixo systems }
      resources(archived: $archived) { \(resourceFields) }
    }
    """)

    public struct ResourceVariables: Encodable, Sendable {
        public var id: String

        public init(id: String) {
            self.id = id
        }
    }

    public struct ArchiveVariables: Encodable, Sendable {
        public var id: String
        public var archived: Bool

        public init(id: String, archived: Bool) {
            self.id = id
            self.archived = archived
        }
    }

    public struct ResourcePayload: Decodable, Sendable {
        public let resource: Resource
    }

    public struct ResourceResult: Decodable, Sendable {
        let payload: FirstPayload<ResourcePayload>

        public var resource: Resource { payload.inner.resource }

        public init(from decoder: Decoder) throws {
            payload = try FirstPayload(from: decoder)
        }
    }

    public static let syncResource = Operation<ResourceVariables, ResourceResult>(name: "SyncResource", document: """
    mutation SyncResource($id: ID!) { syncResource(input: { id: $id }) { resource { \(resourceFields) } } }
    """)

    public static let checkResource = Operation<ResourceVariables, ResourceResult>(name: "CheckResource", document: """
    mutation CheckResource($id: ID!) { checkResource(input: { id: $id }) { resource { \(resourceFields) } } }
    """)

    public static let setDefaultStorage = Operation<ResourceVariables, ResourceResult>(name: "SetDefaultStorage", document: """
    mutation SetDefaultStorage($id: ID!) { setDefaultStorage(input: { id: $id }) { resource { \(resourceFields) } } }
    """)

    public static let setDefaultInference = Operation<ResourceVariables, ResourceResult>(name: "SetDefaultInference", document: """
    mutation SetDefaultInference($id: ID!) { setDefaultInference(input: { id: $id }) { resource { \(resourceFields) } } }
    """)

    public static let archiveResource = Operation<ArchiveVariables, ResourceResult>(name: "ArchiveResource", document: """
    mutation ArchiveResource($id: ID!, $archived: Boolean!) {
      archiveResource(input: { id: $id, archived: $archived }) { resource { \(resourceFields) } }
    }
    """)

    static let settingFields = "key level value defaultValue allowed label note unit"

    public struct SettingsResult: Decodable, Sendable {
        public let administrator: Bool
        public let settings: [Setting]
    }

    public static let settings = Operation<Empty, SettingsResult>(name: "SettingList", document: """
    query SettingList {
      administrator
      settings { \(settingFields) }
    }
    """)

    public struct ServerBuildResult: Decodable, Sendable {
        public let serverBuild: ServerBuild?
    }

    public static let serverBuild = Operation<Empty, ServerBuildResult>(name: "ServerBuild", document: """
    query ServerBuild {
      serverBuild { version migrationNote checkedAfterUpdate { version finishedAt checks { key ok says } } }
    }
    """)

    public struct SetSettingVariables: Encodable, Sendable {
        public var key: String
        public var value: String

        public init(key: String, value: String) {
            self.key = key
            self.value = value
        }
    }

    public struct SetSettingResult: Decodable, Sendable {
        public struct Payload: Decodable, Sendable {
            public let setting: Setting
        }

        public let setSetting: Payload
    }

    public static let setSetting = Operation<SetSettingVariables, SetSettingResult>(name: "SetSetting", document: """
    mutation SetSetting($key: String!, $value: String!) { setSetting(input: { key: $key, value: $value }) { setting { \(settingFields) } } }
    """)
}
