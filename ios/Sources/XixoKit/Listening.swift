import Foundation

public struct Chapter: Codable, Hashable, Sendable, Identifiable {
    public let at: Double
    public let title: String

    public var id: Double { at }

    public init(at: Double, title: String) {
        self.at = at
        self.title = title
    }
}

public struct Stretch: Codable, Hashable, Sendable {
    public let from: Double
    public let to: Double

    public init(from: Double, to: Double) {
        self.from = from
        self.to = to
    }
}

public struct EpisodeDetail: Codable, Hashable, Sendable {
    public let gist: String?
    public let chapters: [Chapter]
    public let ads: [Stretch]
    public let silences: [Stretch]

    public init(gist: String? = nil, chapters: [Chapter] = [], ads: [Stretch] = [], silences: [Stretch] = []) {
        self.gist = gist
        self.chapters = chapters
        self.ads = ads
        self.silences = silences
    }

    public func timed(for playUrl: String) -> EpisodeDetail {
        playUrl.hasPrefix("/references/") ? self : EpisodeDetail(gist: gist, chapters: chapters)
    }

    public func chapter(at time: Double) -> Chapter? {
        chapters.last { $0.at <= time + 0.5 }
    }
}

public struct Moment: Decodable, Hashable, Sendable, Identifiable {
    public let id: String
    public let at: Double
    public let words: String
    public let episode: Episode?
}

public struct Skips: Equatable, Sendable {
    public enum Kind: Sendable {
        case ad, silence
    }

    public struct Jump: Equatable, Sendable {
        public let kind: Kind
        public let from: Double
        public let to: Double
    }

    private static let shortest = 0.4
    private static let late = 1.5

    private let jumps: [Jump]
    private var spared: Set<Double> = []

    public init(_ detail: EpisodeDetail? = nil, ads: Bool = false, silences: Bool = false) {
        let advertising = ads ? detail?.ads ?? [] : []
        let quiet = silences ? detail?.silences ?? [] : []
        let outside = quiet.filter { held in !advertising.contains { $0.from < held.to && held.from < $0.to } }

        jumps = (advertising.map { Jump(kind: .ad, from: $0.from, to: $0.to) } + outside.map { Jump(kind: .silence, from: $0.from, to: $0.to) })
            .filter { $0.to - $0.from >= Self.shortest }
            .sorted { $0.from < $1.from }
    }

    public var starts: [Double] { jumps.map(\.from) }

    public func jump(reaching time: Double) -> Jump? {
        jumps.last { $0.from <= time + 0.1 && time < min($0.from + Self.late, $0.to) && !spared.contains($0.from) }
    }

    public mutating func spare(_ jump: Jump) {
        spared.insert(jump.from)
    }
}

public struct PendingPlaces: Codable, Equatable, Sendable {
    public private(set) var held: [String: Operations.PlaceVariables] = [:]

    public init() {}

    public mutating func keep(_ place: Operations.PlaceVariables) {
        held[place.episodeId] = place
    }

    public mutating func sent(_ place: Operations.PlaceVariables) {
        if held[place.episodeId] == place { held[place.episodeId] = nil }
    }
}

extension Operations {
    static let upNextEpisode = """
    fragment UpNextFields on Episode { ...EpisodeFields gist podcast { ...PodcastFields } }
    \(episode)
    \(podcast)
    """

    public struct UpNextResult: Decodable, Sendable {
        public let upNext: [Episode]
    }

    public static let upNext = Operation<Empty, UpNextResult>(name: "UpNext", document: """
    query UpNext { upNext { ...UpNextFields } }
    \(upNextEpisode)
    """)

    public struct EpisodeOfResult: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public let episode: Episode?
        }

        public let feed: Held?
    }

    public static let episodeOf = Operation<IdVariables, EpisodeOfResult>(name: "FeedEpisode", document: """
    query FeedEpisode($id: ID!) { feed(id: $id) { episode { ...UpNextFields } } }
    \(upNextEpisode)
    """)

    public struct EpisodeDetailResult: Decodable, Sendable {
        public let episode: EpisodeDetail?
    }

    public static let episodeDetail = Operation<IdVariables, EpisodeDetailResult>(name: "EpisodeDetail", document: """
    query EpisodeDetail($id: ID!) {
      episode(id: $id) { gist chapters { at title } ads { from to } silences { from to } }
    }
    """)

    public struct MomentsResult: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public let moments: [Moment]
        }

        public let episode: Held?
    }

    public static let moments = Operation<IdVariables, MomentsResult>(name: "EpisodeMoments", document: """
    query EpisodeMoments($id: ID!) { episode(id: $id) { moments { id at words } } }
    """)

    public struct SaidResult: Decodable, Sendable {
        public let saidInEpisodes: [Moment]
    }

    public static let said = Operation<TermVariables, SaidResult>(name: "SaidInEpisodes", document: """
    query SaidInEpisodes($term: String!) { saidInEpisodes(term: $term) { id at words episode { ...UpNextFields } } }
    \(upNextEpisode)
    """)

    public struct PlayNextResult: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public struct Put: Decodable, Sendable {
                public let id: String
            }

            public let episode: Put
        }

        public let playNext: Held
    }

    public static let playNext = Operation<IdVariables, PlayNextResult>(name: "PlayNext", document: """
    mutation PlayNext($id: ID!) { playNext(input: { id: $id }) { episode { id } } }
    """)

    public struct OpmlVariables: Encodable, Sendable {
        public var opml: String

        public init(opml: String) {
            self.opml = opml
        }
    }

    public struct ImportResult: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public let count: Int
        }

        public let importPodcasts: Held
    }

    public static let importPodcasts = Operation<OpmlVariables, ImportResult>(name: "ImportPodcasts", document: """
    mutation ImportPodcasts($opml: String!) { importPodcasts(input: { opml: $opml }) { count } }
    """)
}
