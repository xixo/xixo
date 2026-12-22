import Foundation

public struct Row: Codable, Identifiable, Hashable, Sendable {
    public struct Parent: Codable, Hashable, Sendable {
        public let id: String
        public let title: String?
        public let key: String
    }

    public struct Email: Codable, Hashable, Sendable {
        public let sender: String?
        public let senderAddress: String?
        public let subject: String?
        public let sentAt: Date?
        public let opening: String?
        public let attachments: Int
        public let messages: Int

        public init(sender: String?, senderAddress: String?, subject: String?, sentAt: Date?, opening: String?,
                    attachments: Int, messages: Int) {
            self.sender = sender
            self.senderAddress = senderAddress
            self.subject = subject
            self.sentAt = sentAt
            self.opening = opening
            self.attachments = attachments
            self.messages = messages
        }

        public var from: String {
            sender ?? senderAddress ?? "Unknown sender"
        }

        public var initials: String {
            let name = (sender ?? senderAddress ?? "").split(separator: "@").first.map(String.init) ?? ""
            let words = name.split(whereSeparator: { " ._-".contains($0) })
                .map { $0.filter { $0.isLetter || $0.isNumber } }
                .filter { !$0.isEmpty }
            let picked = words.count > 1 ? [words[0], words[words.count - 1]] : words
            let letters = picked.compactMap(\.first).map(String.init).joined().uppercased()
            return letters.isEmpty ? "?" : letters
        }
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
    public let email: Email?
    public var episode: Saved?

    public struct Saved: Codable, Hashable, Sendable {
        public let id: String

        public init(id: String) { self.id = id }
    }

    public init(id: String, type: String, key: String, title: String?, mime: String?, summary: String?, thumbnailUrl: String?,
                staged: Bool, analyzedAt: Date?, unsummarized: String?, createdAt: Date, parent: Parent?, email: Email? = nil,
                episode: Saved? = nil) {
        self.episode = episode
        self.id = id
        self.type = type
        self.key = key
        self.title = title
        self.mime = mime
        self.summary = summary
        self.thumbnailUrl = thumbnailUrl
        self.staged = staged
        self.analyzedAt = analyzedAt
        self.unsummarized = unsummarized
        self.createdAt = createdAt
        self.parent = parent
        self.email = email
    }

    public var shown: String {
        if kind == .mime { return ContentTypeName.named(key) }
        let named = title?.isEmpty == false ? title! : key
        return kind == .file ? Title.withoutEnding(named) : named
    }

    public var kind: Kind {
        Kind(type: type)
    }
}

extension Row {
    public init(feed: Feed) {
        self.init(id: feed.id, type: feed.type, key: feed.key, title: feed.title, mime: feed.mime, summary: feed.summary,
                  thumbnailUrl: feed.thumbnailUrl, staged: feed.staged, analyzedAt: feed.analyzedAt,
                  unsummarized: feed.unsummarized, createdAt: feed.createdAt, parent: feed.parent)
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

    public static func named(_ type: String) -> String {
        let kind = Kind(type: type)
        if kind != .other { return kind.label + "s" }
        let bare = type.split(separator: ":").last.map(String.init) ?? type
        return bare.prefix(1).uppercased() + bare.dropFirst()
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
        if kind == .mime { return ContentTypeName.named(key) }
        let named = title?.isEmpty == false ? title! : key
        return kind == .file ? Title.withoutEnding(named) : named
    }

    public var kind: Kind {
        Kind(type: type)
    }

    public var original: Reference? {
        placements.first
    }

    public var media: Media? {
        if let original { return original.media }
        guard staged else { return nil }

        return Media(id: "feed-\(id)", contentUrl: "/feeds/\(id)/content", thumbnailUrl: thumbnailUrl, hiresUrl: nil,
                     filename: shown, contentType: mime ?? "application/octet-stream", gone: false)
    }

    public var placements: [Reference] {
        var seen = Set<String>()
        let originals = references.filter { $0.role == "original" }
        let present = originals.filter { $0.goneAt == nil }

        return (present.isEmpty ? originals : present).filter {
            seen.insert("\($0.resource.id) \($0.locatorKey ?? $0.filename)").inserted
        }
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

public struct Analysis: Decodable, Identifiable, Sendable, Equatable {
    public let id: String
    public let status: String
    public let cause: String?
    public let question: String?
    public let said: String?
    public let error: String?
    public let waiting: String?
    public let drewOn: [Row]
    public let createdAt: Date?
    public let finishedAt: Date?

    public static let settled: Set<String> = ["done", "failed", "cancelled"]

    public var isSettled: Bool {
        Self.settled.contains(status)
    }

    public var isWaiting: Bool {
        status == "parked" || status == "gated"
    }

    public var ranOutOfTime: Bool {
        status == "cancelled" && error == "deadline passed"
    }

    public var unanswered: Bool {
        status == "failed" || ranOutOfTime
    }
}

public struct Place: Decodable, Identifiable, Hashable, Sendable {
    public let id: String
    public let key: String
    public let name: String?
    public let type: String
    public let defaultStorage: Bool
    public let movable: Bool
    public let machineId: String?

    public var shown: String {
        name?.isEmpty == false ? name! : key
    }

    public var organizable: Bool {
        type == "filesystem" && movable && machineId != nil
    }
}

public struct Organizer: Decodable, Identifiable, Sendable, Equatable {
    public struct Folder: Decodable, Sendable, Equatable {
        public let id: String
        public let key: String
        public let name: String?
    }

    public let id: String
    public let key: String
    public let prompt: String
    public let interval: Int?
    public let nextRunAt: Date?
    public let ranAt: Date?
    public let paused: Bool
    public let running: Bool
    public let failure: String?
    public let layout: String
    public let waiting: Int
    public let folder: Folder
}

public enum Counts {
    public static func short(_ count: Int) -> String {
        if count < 1000 { return String(count) }
        if count < 999_500 { return scaled(Double(count) / 1000, "k") }
        return scaled(Double(count) / 1_000_000, "M")
    }

    private static func scaled(_ value: Double, _ unit: String) -> String {
        if value >= 9.95 { return "\(Int(value.rounded()))\(unit)" }

        let tenths = Int((value * 10).rounded())
        return tenths % 10 == 0 ? "\(tenths / 10)\(unit)" : "\(tenths / 10).\(tenths % 10)\(unit)"
    }
}

public struct Media: Identifiable, Hashable, Sendable {
    public let id: String
    public let contentUrl: String
    public let thumbnailUrl: String?
    public let hiresUrl: String?
    public let filename: String
    public let contentType: String
    public let gone: Bool

    public static let cut: Set<String> = ["video/x-matroska", "video/x-msvideo", "video/avi", "video/x-ms-wmv", "video/x-flv"]

    public var streamPath: String? {
        let parts = contentUrl.split(separator: "/")
        guard Media.cut.contains(contentType), parts.count == 3, parts[0] == "references", parts[2] == "content",
              !parts[1].isEmpty, parts[1].allSatisfy(\.isNumber) else { return nil }

        return "/references/\(parts[1])/stream"
    }

    public static func refused(_ status: Int, _ said: String) -> Bool {
        (status == 422 || status == 502) && XixoError.words(said) != nil
    }

    public var plays: Bool {
        contentType.hasPrefix("video/") || contentType.hasPrefix("audio/")
    }

    public var isImage: Bool {
        contentType.hasPrefix("image/")
    }
}

public extension Reference {
    var media: Media {
        Media(id: id, contentUrl: contentUrl, thumbnailUrl: thumbnailUrl, hiresUrl: hiresUrl,
              filename: filename, contentType: contentType, gone: goneAt != nil)
    }
}

public struct Recording: Decodable, Hashable, Sendable {
    public let duration: Double?
    public let recordedAt: Date?
    public let transcript: String?
    public let folder: String?
    public let deleted: Bool
    public let memo: Bool

    public init(duration: Double? = nil, recordedAt: Date? = nil, transcript: String? = nil, folder: String? = nil,
                deleted: Bool = false, memo: Bool = false) {
        self.duration = duration
        self.recordedAt = recordedAt
        self.transcript = transcript
        self.folder = folder
        self.deleted = deleted
        self.memo = memo
    }

    public var lines: [Transcript.Line] {
        Transcript.lines(transcript ?? "")
    }

    public static func length(_ seconds: Double) -> String {
        let whole = Duration.seconds(seconds.rounded())
        return seconds >= 3600 ? whole.formatted(.time(pattern: .hourMinuteSecond)) : whole.formatted(.time(pattern: .minuteSecond))
    }
}

public struct RecordingRow: Decodable, Identifiable, Hashable, Sendable {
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
    public let parent: Row.Parent?
    public let recording: Recording?

    public var row: Row {
        Row(id: id, type: type, key: key, title: title, mime: mime, summary: summary, thumbnailUrl: thumbnailUrl, staged: staged,
            analyzedAt: analyzedAt, unsummarized: unsummarized, createdAt: createdAt, parent: parent)
    }

    public var shown: String {
        title?.isEmpty == false ? title! : key
    }

    public var moment: Date {
        recording?.recordedAt ?? createdAt
    }
}

public struct RecordingPage: Decodable, Sendable {
    public let hasMore: Bool
    public let nextCursor: String?
    public let total: Int
    public let nodes: [RecordingRow]

    public static let empty = RecordingPage(hasMore: false, nextCursor: nil, total: 0, nodes: [])

    public init(hasMore: Bool, nextCursor: String?, total: Int, nodes: [RecordingRow]) {
        self.hasMore = hasMore
        self.nextCursor = nextCursor
        self.total = total
        self.nodes = nodes
    }
}

public enum Transcript {
    public struct Line: Identifiable, Hashable, Sendable {
        public let id: Int
        public let at: Double
        public let text: String

        public var stamp: String {
            Recording.length(at)
        }
    }

    public static func lines(_ text: String) -> [Line] {
        var lines: [Line] = []
        var last = 0.0

        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }

            var at = last
            var said = line
            if line.hasPrefix("["), let close = line.firstIndex(of: "]") {
                let parts = line[line.index(after: line.startIndex)..<close].split(separator: ":").compactMap { Double($0) }
                if parts.count == 3 {
                    at = parts[0] * 3600 + parts[1] * 60 + parts[2]
                    said = line[line.index(after: close)...].trimmingCharacters(in: .whitespaces)
                }
            }
            guard !said.isEmpty else { continue }

            last = at
            lines.append(Line(id: lines.count, at: at, text: said))
        }

        return lines
    }

    public static func current(in lines: [Line], at time: Double) -> Line.ID? {
        lines.last { $0.at <= time + 0.25 }?.id
    }
}

public enum Title {
    public static func withoutEnding(_ name: String) -> String {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return name }
        let ending = name[name.index(after: dot)...]
        guard (1...5).contains(ending.count), ending.allSatisfy({ $0.isLetter || $0.isNumber }) else { return name }
        let kept = name[..<dot].trimmingCharacters(in: .whitespaces)
        return kept.isEmpty ? name : kept
    }
}
