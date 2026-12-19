import Foundation

public struct Album: Decodable, Identifiable, Hashable, Sendable {
    public struct Cover: Decodable, Hashable, Sendable {
        public let id: String
        public let thumbnailUrl: String?
    }

    public let key: String
    public let title: String
    public let artist: String?
    public let year: Int?
    public let trackCount: Int
    public let artUrl: String?
    public let cover: Cover?

    public var id: String { key }

    public var art: String? { artUrl ?? cover?.thumbnailUrl }

    public var byline: String {
        [artist, year.map(String.init)].compactMap { $0 }.joined(separator: " · ")
    }
}

public struct Song: Decodable, Identifiable, Hashable, Sendable {
    public struct Held: Decodable, Hashable, Sendable {
        public struct File: Decodable, Hashable, Sendable {
            public let id: String
            public let role: String
            public let filename: String
            public let contentType: String
            public let contentUrl: String
            public let goneAt: Date?
        }

        public let id: String
        public let thumbnailUrl: String?
        public let references: [File]
    }

    public let id: String
    public let title: String
    public let artist: String?
    public let album: String?
    public let albumKey: String?
    public let number: Int?
    public let disc: Int?
    public let seconds: Double?
    public let feed: Held

    public var media: Media? {
        let originals = feed.references.filter { $0.role == "original" && $0.contentType.hasPrefix("audio/") }
        guard let file = originals.first(where: { $0.goneAt == nil }) ?? originals.first else { return nil }

        return Media(id: file.id, contentUrl: file.contentUrl, thumbnailUrl: feed.thumbnailUrl, hiresUrl: nil,
                     filename: file.filename, contentType: file.contentType, gone: file.goneAt != nil)
    }

    public static func clock(_ seconds: Double?) -> String {
        guard let seconds, seconds.isFinite, seconds > 0 else { return "" }
        let total = Int(seconds.rounded())
        let hours = total / 3600, minutes = (total % 3600) / 60, rest = total % 60

        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
    }
}

extension Operations {
    static let song = """
    fragment SongFields on Track {
      id title artist album albumKey number disc seconds
      feed { id thumbnailUrl references { id role filename contentType contentUrl goneAt } }
    }
    """

    public struct AlbumsResult: Decodable, Sendable {
        public let albums: [Album]
    }

    public static let albums = Operation<Empty, AlbumsResult>(name: "Albums", document: """
    query Albums { albums { key title artist year trackCount artUrl cover { id thumbnailUrl } } }
    """)

    public struct KeyVariables: Encodable, Sendable {
        public var key: String

        public init(key: String) {
            self.key = key
        }
    }

    public struct AlbumResult: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public let artUrl: String?
            public let tracks: [Song]
        }

        public let album: Held?
    }

    public static let album = Operation<KeyVariables, AlbumResult>(name: "AlbumTracks", document: """
    query AlbumTracks($key: ID!) { album(key: $key) { artUrl tracks { ...SongFields } } }
    \(song)
    """)

    public struct QueryVariables: Encodable, Sendable {
        public var query: String

        public init(query: String) {
            self.query = query
        }
    }

    public struct SongsResult: Decodable, Sendable {
        public let tracks: [Song]
    }

    public static let songs = Operation<QueryVariables, SongsResult>(name: "Tracks", document: """
    query Tracks($query: String!) { tracks(query: $query) { ...SongFields } }
    \(song)
    """)

    public struct SongResult: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public let track: Song?
        }

        public let feed: Held?
    }

    public static let songOf = Operation<IdVariables, SongResult>(name: "FeedTrack", document: """
    query FeedTrack($id: ID!) { feed(id: $id) { track { ...SongFields } } }
    \(song)
    """)
}
