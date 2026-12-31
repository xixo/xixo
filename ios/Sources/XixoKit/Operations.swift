import Foundation

public enum Operations {
    static let row = """
    fragment Row on Feed {
      id type key title mime summary thumbnailUrl staged analyzedAt unsummarized createdAt
      episode { id }
      parent { id title key }
      email { sender senderAddress subject sentAt opening attachments messages bulk }
    }
    """

    public struct SliceVariables: Encodable, Sendable, Hashable {
        public var kind: String?
        public var kinds: [String]?
        public var within: String?
        public var analysis: String?
        public var resourceId: String?

        public init?(kinds: some Collection<String>, within: String? = nil, analysis: String? = nil,
                     resourceId: String? = nil) {
            guard !kinds.isEmpty || within != nil || analysis != nil || resourceId != nil else { return nil }
            if kinds.count == 1 { kind = kinds.first } else if !kinds.isEmpty { self.kinds = kinds.sorted() }
            self.within = within
            self.analysis = analysis
            self.resourceId = resourceId
        }
    }

    public struct ListVariables: Encodable, Sendable {
        public var types: [String]?
        public var slice: SliceVariables?
        public var topLevel: Bool?
        public var order: String?
        public var after: String?
        public var limit: Int?

        public init(types: [String]? = nil, slice: SliceVariables? = nil, topLevel: Bool? = true, order: String? = nil,
                    after: String? = nil, limit: Int? = 50) {
            self.types = types
            self.slice = slice
            self.topLevel = topLevel
            self.order = order
            self.after = after
            self.limit = limit
        }
    }

    public struct CatalogResult: Decodable, Sendable {
        public let tenant: Tenant?
        public let feeds: Page
    }

    public static let catalog = Operation<ListVariables, CatalogResult>(name: "Catalog", document: """
    query Catalog($types: [String!], $slice: SliceInput, $topLevel: Boolean, $after: ID, $limit: Int) {
      tenant { id name subdomain }
      feeds(types: $types, slice: $slice, topLevel: $topLevel, asked: false, after: $after, limit: $limit) {
        hasMore nextCursor total
        nodes { ...Row }
      }
    }
    \(row)
    """)

    public static let catalogOrdered = Operation<ListVariables, CatalogResult>(name: "CatalogOrdered", document: """
    query CatalogOrdered($types: [String!], $slice: SliceInput, $topLevel: Boolean, $order: String, $after: ID, $limit: Int) {
      tenant { id name subdomain }
      feeds(types: $types, slice: $slice, topLevel: $topLevel, asked: false, order: $order, after: $after, limit: $limit) {
        hasMore nextCursor total
        nodes { ...Row }
      }
    }
    \(row)
    """)

    public struct SearchVariables: Encodable, Sendable {
        public var query: String
        public var types: [String]?
        public var slice: SliceVariables?
        public var after: String?
        public var limit: Int?

        public init(query: String, types: [String]? = nil, slice: SliceVariables? = nil, after: String? = nil, limit: Int? = 50) {
            self.query = query
            self.types = types
            self.slice = slice
            self.after = after
            self.limit = limit
        }
    }

    public struct SearchResult: Decodable, Sendable {
        public let search: Page
    }

    public static let search = Operation<SearchVariables, SearchResult>(name: "Search", document: """
    query Search($query: String, $types: [String!], $slice: SliceInput, $after: ID, $limit: Int) {
      search(query: $query, types: $types, slice: $slice, after: $after, limit: $limit) {
        hasMore nextCursor total
        nodes { ...Row }
      }
    }
    \(row)
    """)

    public struct IdVariables: Encodable, Sendable {
        public var id: String

        public init(id: String) {
            self.id = id
        }
    }

    public struct FeedResult: Decodable, Sendable {
        public let feed: Feed?
    }

    public static let feed = Operation<IdVariables, FeedResult>(name: "FeedDetail", document: """
    query FeedDetail($id: ID!) {
      feed(id: $id) {
        ...Row
        note expiresAt asked connectedCount
        details { group step item label value }
        children { ...Row }
        thread { ...Row }
        tags { ...Row }
        mimes { ...Row }
        references {
          id role locatorKey filename contentType size contentUrl thumbnailUrl hiresUrl analyzedAt goneAt
          resource { id key type }
        }
      }
    }
    \(row)
    """)

    public struct RecordingResult: Decodable, Sendable {
        public let feed: Recorded?

        public struct Recorded: Decodable, Sendable {
            public let recording: Recording?
        }
    }

    public static let recording = Operation<IdVariables, RecordingResult>(name: "RecordingDetail", document: """
    query RecordingDetail($id: ID!) {
      feed(id: $id) {
        recording { duration recordedAt transcript folder deleted memo }
      }
    }
    """)

    public struct RecordingsVariables: Encodable, Sendable {
        public var slice = SliceVariables(kinds: ["audio"])
        public var topLevel: Bool? = true
        public var after: String?
        public var limit: Int?

        public init(after: String? = nil, limit: Int? = 50) {
            self.after = after
            self.limit = limit
        }
    }

    public struct RecordingsResult: Decodable, Sendable {
        public let feeds: RecordingPage
    }

    public static let recordings = Operation<RecordingsVariables, RecordingsResult>(name: "Recordings", document: """
    query Recordings($slice: SliceInput, $topLevel: Boolean, $after: ID, $limit: Int) {
      feeds(slice: $slice, topLevel: $topLevel, after: $after, limit: $limit) {
        hasMore nextCursor total
        nodes { ...Row recording { duration recordedAt memo deleted } }
      }
    }
    \(row)
    """)

    public struct ConnectedVariables: Encodable, Sendable {
        public var connectedTo: String
        public var after: String?
        public var limit: Int?

        public init(connectedTo: String, after: String? = nil, limit: Int? = 50) {
            self.connectedTo = connectedTo
            self.after = after
            self.limit = limit
        }
    }

    public struct FeedsResult: Decodable, Sendable {
        public let feeds: Page
    }

    public static let connected = Operation<ConnectedVariables, FeedsResult>(name: "Connected", document: """
    query Connected($connectedTo: ID!, $after: ID, $limit: Int) {
      feeds(connectedTo: $connectedTo, types: ["xixo:file", "xixo:note", "xixo:address"], after: $after, limit: $limit) {
        hasMore nextCursor total
        nodes { ...Row }
      }
    }
    \(row)
    """)

    public struct TypesResult: Decodable, Sendable {
        public struct Count: Decodable, Sendable, Hashable {
            public let type: String
            public let count: Int
        }

        public struct Total: Decodable, Sendable {
            public let total: Int
        }

        public let types: [Count]
        public let notes: Total?

        public var withoutAsks: [Count] {
            guard let notes else { return types }
            return types.map { $0.type == "xixo:note" ? Count(type: $0.type, count: notes.total) : $0 }
        }
    }

    public static let types = Operation<Empty, TypesResult>(name: "Types", document: """
    query Types {
      types { type count }
      notes: feeds(type: "xixo:note", topLevel: true, asked: false, limit: 1) { total }
    }
    """)

    public struct KindCountsResult: Decodable, Sendable {
        public struct Counts: Decodable, Sendable {
            public let kind: [SliceCount]
        }

        public let sliceCounts: Counts
    }

    public struct SliceCount: Decodable, Sendable, Hashable {
        public let key: String
        public let count: Int
    }

    public static let kindCounts = Operation<Empty, KindCountsResult>(name: "KindCounts", document: """
    query KindCounts { sliceCounts(topLevel: true) { kind { key count } } }
    """)
}

extension Operations {
    public struct AskVariables: Encodable, Sendable {
        public var question: String
        public var feedId: String?
        public var aboutId: String?

        public init(question: String, feedId: String? = nil, aboutId: String? = nil) {
            self.question = question
            self.feedId = feedId
            self.aboutId = aboutId
        }
    }

    public struct AskResult: Decodable, Sendable {
        public struct Payload: Decodable, Sendable {
            public let feed: Row
            public let analysis: Analysis
        }

        public let askCatalog: Payload
    }

    static let analysisFields = "id status cause question said error waiting createdAt finishedAt drewOn { ...Row }"

    public static let ask = Operation<AskVariables, AskResult>(name: "Ask", document: """
    mutation Ask($question: String!, $feedId: ID, $aboutId: ID) {
      askCatalog(input: { question: $question, feedId: $feedId, aboutId: $aboutId }) {
        feed { ...Row }
        analysis { \(analysisFields) }
      }
    }
    \(row)
    """)

    public struct AnalysisResult: Decodable, Sendable {
        public let analysis: Analysis?
    }

    public static let analysis = Operation<IdVariables, AnalysisResult>(name: "Answer", document: """
    query Answer($id: ID!) {
      analysis(id: $id) { \(analysisFields) }
    }
    \(row)
    """)

    public struct AskedResult: Decodable, Sendable {
        public struct Asked: Decodable, Sendable {
            public let id: String
            public let title: String?
            public let analyses: [Analysis]
        }

        public let feed: Asked?
    }

    public static let asked = Operation<IdVariables, AskedResult>(name: "Asked", document: """
    query Asked($id: ID!) {
      feed(id: $id) {
        id title
        analyses { \(analysisFields) }
      }
    }
    \(row)
    """)

    public struct AsksVariables: Encodable, Sendable {
        public var after: String?
        public var limit: Int?

        public init(after: String? = nil, limit: Int? = 50) {
            self.after = after
            self.limit = limit
        }
    }

    public struct AsksResult: Decodable, Sendable {
        public let feeds: Page
    }

    public static let asks = Operation<AsksVariables, AsksResult>(name: "Asks", document: """
    query Asks($after: ID, $limit: Int) {
      feeds(asked: true, after: $after, limit: $limit) {
        hasMore nextCursor total
        nodes { ...Row }
      }
    }
    \(row)
    """)

    public struct PlacesResult: Decodable, Sendable {
        public let resources: [Place]
    }

    public static let places = Operation<Empty, PlacesResult>(name: "Places", document: """
    query Places {
      resources { id key name type defaultStorage movable machineId }
    }
    """)

    static let organizerFields = "id key prompt interval nextRunAt ranAt paused running failure layout waiting folder { id key name }"

    public struct OrganizersResult: Decodable, Sendable {
        public let organizers: [Organizer]
    }

    public static let organizers = Operation<Empty, OrganizersResult>(name: "Organizers", document: """
    query Organizers { organizers { \(organizerFields) } }
    """)

    public struct SaveOrganizerVariables: Encodable, Sendable {
        public var id: String?
        public var folderId: String?
        public var prompt: String
        public var interval: Int?
        public var layout: String?

        public init(id: String? = nil, folderId: String? = nil, prompt: String, interval: Int? = nil, layout: String? = nil) {
            self.id = id
            self.folderId = folderId
            self.prompt = prompt
            self.interval = interval
            self.layout = layout
        }
    }

    public struct SaveOrganizerResult: Decodable, Sendable {
        public struct Payload: Decodable, Sendable {
            public let organizer: Organizer
        }

        public let saveOrganizer: Payload
    }

    public static let saveOrganizer = Operation<SaveOrganizerVariables, SaveOrganizerResult>(name: "SaveOrganizer", document: """
    mutation SaveOrganizer($id: ID, $folderId: ID, $prompt: String!, $interval: Int, $layout: String) {
      saveOrganizer(input: { id: $id, folderId: $folderId, prompt: $prompt, interval: $interval, layout: $layout }) {
        organizer { \(organizerFields) }
      }
    }
    """)
}

extension Operations {
    public struct NoteVariables: Encodable, Sendable {
        public var id: String
        public var note: String?

        public init(id: String, note: String?) {
            self.id = id
            self.note = note
        }
    }

    public struct Changed: Decodable, Sendable {
        public struct Payload: Decodable, Sendable {
            public let feed: Row
        }
    }

    public struct NoteResult: Decodable, Sendable {
        public let noteFeed: Changed.Payload
    }

    public static let note = Operation<NoteVariables, NoteResult>(name: "NoteFeed", document: """
    mutation NoteFeed($id: ID!, $note: String) {
      noteFeed(input: { id: $id, note: $note }) { feed { ...Row } }
    }
    \(row)
    """)

    public struct RenameVariables: Encodable, Sendable {
        public var id: String
        public var title: String

        public init(id: String, title: String) {
            self.id = id
            self.title = title
        }
    }

    public struct RenameResult: Decodable, Sendable {
        public let renameFeed: Changed.Payload
    }

    public struct ForgetResult: Decodable, Sendable {}

    public static let forget = Operation<IdVariables, ForgetResult>(name: "ForgetFeed", document: """
    mutation ForgetFeed($id: ID!) {
      forgetFeed(input: { id: $id }) { forgotten }
    }
    """)

    public static let rename = Operation<RenameVariables, RenameResult>(name: "RenameFeed", document: """
    mutation RenameFeed($id: ID!, $title: String!) {
      renameFeed(input: { id: $id, title: $title }) { feed { ...Row } }
    }
    \(row)
    """)

    public struct TagVariables: Encodable, Sendable {
        public var ids: [String]
        public var tag: String
        public var tagged: Bool

        public init(ids: [String], tag: String, tagged: Bool = true) {
            self.ids = ids
            self.tag = tag
            self.tagged = tagged
        }
    }

    public struct TagResult: Decodable, Sendable {
        public struct Tagged: Decodable, Sendable {
            public struct Held: Decodable, Sendable {
                public let id: String
            }

            public let feeds: [Held]
        }

        public let tagFeeds: Tagged
    }

    public static let tag = Operation<TagVariables, TagResult>(name: "TagFeeds", document: """
    mutation TagFeeds($ids: [ID!]!, $tag: String!, $tagged: Boolean) {
      tagFeeds(input: { ids: $ids, tag: $tag, tagged: $tagged }) { feeds { id } }
    }
    """)

    public struct TagCount: Decodable, Sendable, Identifiable, Hashable {
        public let id: String
        public let key: String
        public let title: String?
        public let connectedCount: Int

        public init(id: String, key: String, title: String? = nil, connectedCount: Int) {
            self.id = id
            self.key = key
            self.title = title
            self.connectedCount = connectedCount
        }

        public var shown: String {
            title?.isEmpty == false ? title! : key
        }
    }

    public struct TagsResult: Decodable, Sendable {
        public struct Nodes: Decodable, Sendable {
            public let nodes: [TagCount]
        }

        public let feeds: Nodes

        public var all: [TagCount] {
            feeds.nodes.sorted {
                $0.connectedCount == $1.connectedCount
                    ? $0.shown.localizedStandardCompare($1.shown) == .orderedAscending
                    : $0.connectedCount > $1.connectedCount
            }
        }

        public var used: [TagCount] {
            all.filter { $0.connectedCount > 0 }
        }
    }

    public static let tags = Operation<Empty, TagsResult>(name: "Tags", document: """
    query Tags {
      feeds(types: ["xixo:tag"], limit: 200) {
        nodes { id key title connectedCount }
      }
    }
    """)
}
