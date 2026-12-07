import Foundation

public struct Row: Decodable, Identifiable, Hashable, Sendable {
    public struct Parent: Decodable, Hashable, Sendable {
        public let id: String
        public let title: String?
        public let key: String
    }

    public let id: String
    public let type: String
    public let key: String
    public let title: String?
    public let mime: String?
    public let summary: String?
    public let thumbnailUrl: String?
    public let staged: Bool
    public let analyzedAt: Date?
    public let unsummarized: String?
    public let createdAt: Date
    public let parent: Parent?

    public var shown: String {
        title?.isEmpty == false ? title! : key
    }

    public var kind: Kind {
        Kind(type: type)
    }
}

public enum Kind: String, Sendable, CaseIterable {
    case file = "xixo:file"
    case note = "xixo:note"
    case address = "xixo:address"
    case tag = "xixo:tag"
    case mime = "xixo:mime"
    case other

    public init(type: String) {
        self = Kind(rawValue: type) ?? .other
    }

    public var label: String {
        switch self {
        case .file: "File"
        case .note: "Note"
        case .address: "Address"
        case .tag: "Tag"
        case .mime: "Content type"
        case .other: "Item"
        }
    }

    public var symbol: String {
        switch self {
        case .file: "doc"
        case .note: "note.text"
        case .address: "at"
        case .tag: "tag"
        case .mime: "shippingbox"
        case .other: "circle.dashed"
        }
    }
}

public struct Page: Decodable, Sendable {
    public let hasMore: Bool
    public let nextCursor: String?
    public let total: Int
    public let nodes: [Row]

    public static let empty = Page(hasMore: false, nextCursor: nil, total: 0, nodes: [])

    public init(hasMore: Bool, nextCursor: String?, total: Int, nodes: [Row]) {
        self.hasMore = hasMore
        self.nextCursor = nextCursor
        self.total = total
        self.nodes = nodes
    }
}

public struct Tenant: Decodable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let subdomain: String
}

public struct Detail: Decodable, Hashable, Sendable {
    public let group: String
    public let step: String
    public let item: Int?
    public let label: String
    public let value: String
}

public struct Reference: Decodable, Identifiable, Hashable, Sendable {
    public struct Place: Decodable, Hashable, Sendable {
        public let id: String
        public let key: String
        public let type: String
    }

    public let id: String
    public let role: String
    public let locatorKey: String?
    public let filename: String
    public let contentType: String
    public let size: String?
    public let contentUrl: String
    public let thumbnailUrl: String?
    public let hiresUrl: String?
    public let analyzedAt: Date?
    public let goneAt: Date?
    public let resource: Place

    public var bytes: Int64? {
        size.flatMap { Int64($0) }
    }
}

public struct Feed: Decodable, Identifiable, Sendable {
    public let id: String
    public let type: String
    public let key: String
    public let title: String?
    public let mime: String?
    public let summary: String?
    public let thumbnailUrl: String?
    public let staged: Bool
    public let analyzedAt: Date?
    public let unsummarized: String?
    public let createdAt: Date
    public let note: String?
    public let expiresAt: Date?
    public let asked: Bool
    public let details: [Detail]
    public let connectedCount: Int
    public let parent: Row.Parent?
    public let children: [Row]
    public let thread: [Row]
    public let tags: [Row]
    public let mimes: [Row]
    public let references: [Reference]

    public var shown: String {
        title?.isEmpty == false ? title! : key
    }

    public var kind: Kind {
        Kind(type: type)
    }

    public var original: Reference? {
        references.first { $0.role == "original" } ?? references.first
    }

    public var groupedDetails: [(group: String, details: [Detail])] {
        var order: [String] = []
        var held: [String: [Detail]] = [:]

        for detail in details {
            if held[detail.group] == nil { order.append(detail.group) }
            held[detail.group, default: []].append(detail)
        }

        return order.map { ($0, held[$0] ?? []) }
    }
}
