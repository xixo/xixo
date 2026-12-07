import Foundation

public enum Operations {
    static let row = """
    fragment Row on Feed {
      id type key title mime summary thumbnailUrl staged analyzedAt unsummarized createdAt
      parent { id title key }
    }
    """

    public struct ListVariables: Encodable, Sendable {
        public var types: [String]?
        public var topLevel: Bool?
        public var after: String?
        public var limit: Int?

        public init(types: [String]? = nil, topLevel: Bool? = true, after: String? = nil, limit: Int? = 50) {
            self.types = types
            self.topLevel = topLevel
            self.after = after
            self.limit = limit
        }
    }

    public struct CatalogResult: Decodable, Sendable {
        public let tenant: Tenant?
        public let feeds: Page
    }

    public static let catalog = Operation<ListVariables, CatalogResult>(name: "Catalog", document: """
    query Catalog($types: [String!], $topLevel: Boolean, $after: ID, $limit: Int) {
      tenant { id name subdomain }
      feeds(types: $types, topLevel: $topLevel, after: $after, limit: $limit) {
        hasMore nextCursor total
        nodes { ...Row }
      }
    }
    \(row)
    """)

    public struct SearchVariables: Encodable, Sendable {
        public var query: String
        public var types: [String]?
        public var after: String?
        public var limit: Int?

        public init(query: String, types: [String]? = nil, after: String? = nil, limit: Int? = 50) {
            self.query = query
            self.types = types
            self.after = after
            self.limit = limit
        }
    }

    public struct SearchResult: Decodable, Sendable {
        public let search: Page
    }

    public static let search = Operation<SearchVariables, SearchResult>(name: "Search", document: """
    query Search($query: String, $types: [String!], $after: ID, $limit: Int) {
      search(query: $query, types: $types, after: $after, limit: $limit) {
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

    public struct TypesResult: Decodable, Sendable {
        public struct Count: Decodable, Sendable, Hashable {
            public let type: String
            public let count: Int
        }

        public let types: [Count]
    }

    public static let types = Operation<Empty, TypesResult>(name: "Types", document: """
    query Types { types { type count } }
    """)
}
