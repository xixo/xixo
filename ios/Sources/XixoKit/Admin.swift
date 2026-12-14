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

    public func shown(_ option: String) -> String {
        guard let unit, !unit.isEmpty else { return option.capitalized }
        return unit == "%" ? "\(option)%" : "\(option) \(unit)"
    }
}

public struct ServerUpdates: Decodable, Sendable, Equatable {
    public struct Updater: Decodable, Sendable, Equatable {
        public let version: String?
        public let newest: String?
        public let newestRevision: String?
        public let newestCreated: String?
        public let behind: Bool?
    }

    public struct Container: Decodable, Sendable, Equatable {
        public let name: String?
        public let service: String?
        public let state: String?
        public let health: String?
        public let stale: Bool?
    }

    public struct Image: Decodable, Sendable, Equatable, Identifiable {
        public let name: String?
        public let current: String?
        public let previous: String?
        public let created: String?
        public let revision: String?
        public let version: String?
        public let target: String?
        public let containers: [Container]?

        public var id: String { name ?? "" }
    }

    public struct Event: Decodable, Sendable, Equatable, Identifiable {
        public let at: String?
        public let action: String?
        public let kind: String?
        public let digest: String?
        public let error: String?
        public let by: String?
        public let channel: String?

        public var id: String { "\(at ?? "")\(action ?? "")\(kind ?? "")" }
    }

    public let manual: Bool?
    public let channel: String?
    public let paused: Bool?
    public let checkedAt: String?
    public let migrationNote: String?
    public let rollbackNote: String?
    public let updater: Updater?
    public let images: [Image]?
    public let events: [Event]?

    public var server: Image? {
        images?.first { $0.name == "xixo" } ?? images?.first
    }

    public var running: String? {
        server?.version ?? server?.revision.map { String($0.prefix(8)) }
    }

    public var newest: String? {
        server?.target.flatMap { target in target == server?.current ? nil : target }
    }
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
    machine { hostname system model kind version release current updates updateState connected seenAt folders writable }
    """

    public struct ResourcesVariables: Encodable, Sendable {
        public var archived: Bool?

        public init(archived: Bool? = nil) {
            self.archived = archived
        }
    }

    public struct ResourcesResult: Decodable, Sendable {
        public let administrator: Bool
        public let resources: [Resource]
    }

    public static let resources = Operation<ResourcesVariables, ResourcesResult>(name: "ResourceList", document: """
    query ResourceList($archived: Boolean) {
      administrator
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
    static let serverUpdatesFields = """
    manual channel paused checkedAt migrationNote rollbackNote
    updater { version newest newestRevision newestCreated behind }
    images { name current previous created revision version target containers { name service state health stale } }
    events { at action kind digest error by channel }
    """

    public struct SettingsResult: Decodable, Sendable {
        public let administrator: Bool
        public let settings: [Setting]
        public let serverUpdates: ServerUpdates?
    }

    public static let settings = Operation<Empty, SettingsResult>(name: "SettingList", document: """
    query SettingList {
      administrator
      settings { \(settingFields) }
      serverUpdates { \(serverUpdatesFields) }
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

    public struct ServerUpdateVariables: Encodable, Sendable {
        public var action: String
        public var channel: String?

        public init(action: String, channel: String? = nil) {
            self.action = action
            self.channel = channel
        }
    }

    public struct ServerUpdateResult: Decodable, Sendable {
        public struct Payload: Decodable, Sendable {
            public let serverUpdates: ServerUpdates
        }

        public let requestServerUpdate: Payload
    }

    public static let requestServerUpdate = Operation<ServerUpdateVariables, ServerUpdateResult>(name: "RequestServerUpdate", document: """
    mutation RequestServerUpdate($action: String!, $channel: String) {
      requestServerUpdate(input: { action: $action, channel: $channel }) { serverUpdates { \(serverUpdatesFields) } }
    }
    """)
}
