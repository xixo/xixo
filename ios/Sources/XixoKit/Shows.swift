import Foundation

public struct Shown: Decodable, Identifiable, Hashable, Sendable {
    public struct Cover: Decodable, Hashable, Sendable {
        public let id: String
        public let thumbnailUrl: String?
    }

    public struct Person: Decodable, Hashable, Sendable {
        public let name: String
        public let `as`: String?
    }

    public struct Episode: Decodable, Identifiable, Hashable, Sendable {
        public struct Held: Decodable, Hashable, Sendable {
            public let id: String
        }

        public let id: String
        public let season: Int?
        public let episode: Int?
        public let title: String?
        public let aired: String?
        public let summary: String?
        public let seconds: Double?
        public let feed: Held

        public var named: String {
            title ?? episode.map { "Episode \($0)" } ?? "Episode"
        }

        public var said: String {
            [aired.flatMap(Shown.day), Shown.minutes(seconds.map { Int(($0 / 60).rounded()) })]
                .compactMap { $0 }.joined(separator: " · ")
        }
    }

    public struct Season: Identifiable, Hashable, Sendable {
        public let number: Int?
        public let episodes: [Episode]

        public var id: Int { number ?? -1 }

        public var name: String {
            guard let number else { return "Other episodes" }
            return number == 0 ? "Specials" : "Season \(number)"
        }
    }

    public let key: String
    public let kind: String
    public let title: String
    public let year: Int?
    public let count: Int
    public let found: Bool
    public let posterUrl: String?
    public let feed: Cover?
    public let summary: String?
    public let genres: [String]?
    public let runtime: Int?
    public let directors: [String]?
    public let cast: [Person]?
    public let episodes: [Episode]?

    public init(key: String, kind: String, title: String, year: Int? = nil, count: Int = 1, found: Bool = false,
                posterUrl: String? = nil, feed: Cover? = nil, summary: String? = nil, genres: [String]? = nil,
                runtime: Int? = nil, directors: [String]? = nil, cast: [Person]? = nil, episodes: [Episode]? = nil) {
        self.key = key
        self.kind = kind
        self.title = title
        self.year = year
        self.count = count
        self.found = found
        self.posterUrl = posterUrl
        self.feed = feed
        self.summary = summary
        self.genres = genres
        self.runtime = runtime
        self.directors = directors
        self.cast = cast
        self.episodes = episodes
    }

    public var id: String { key }

    public var movie: Bool { kind == "movie" }

    public var poster: String? { posterUrl ?? feed?.thumbnailUrl }

    public var byline: String {
        if movie { return year.map(String.init) ?? "" }

        return [year.map(String.init), count == 1 ? "1 episode" : "\(count) episodes"]
            .compactMap { $0 }.joined(separator: " · ")
    }

    public var details: String {
        [year.map(String.init), Self.minutes(runtime), genres.map { $0.prefix(3).joined(separator: ", ") }]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    public var seasons: [Season] {
        var order: [Int?] = []
        var held: [Int?: [Episode]] = [:]
        for episode in episodes ?? [] {
            if held[episode.season] == nil { order.append(episode.season) }
            held[episode.season, default: []].append(episode)
        }
        return order.map { Season(number: $0, episodes: held[$0] ?? []) }
    }

    public var credit: String {
        movie ? "Details from Wikidata and Wikipedia." : "Details from TVmaze, shared under CC BY-SA."
    }

    public func matches(_ query: String) -> Bool {
        let words = query.lowercased().split(whereSeparator: \.isWhitespace)
        let said = "\(title) \(year.map(String.init) ?? "")".lowercased()
        return words.allSatisfy { said.contains($0) }
    }

    public static func minutes(_ total: Int?) -> String? {
        guard let total, total > 0 else { return nil }
        let hours = total / 60, left = total % 60
        if hours == 0 { return "\(left) min" }
        return left == 0 ? "\(hours) h" : "\(hours) h \(left) min"
    }

    static func day(_ said: String) -> String? {
        let reading = DateFormatter()
        reading.locale = Locale(identifier: "en_US_POSIX")
        reading.dateFormat = "yyyy-MM-dd"
        guard let date = reading.date(from: said) else { return nil }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}

extension Operations {
    static let shownCard = """
    fragment ShownFields on Shown { key kind title year count found posterUrl feed { id thumbnailUrl } }
    """

    public struct KindVariables: Encodable, Sendable {
        public var kind: String

        public init(kind: String) {
            self.kind = kind
        }
    }

    public struct ShowsResult: Decodable, Sendable {
        public let shows: [Shown]
    }

    public struct ShownResult: Decodable, Sendable {
        public let shown: Shown?
    }

    public static let shows = Operation<KindVariables, ShowsResult>(name: "Shows", document: """
    query Shows($kind: String!) { shows(kind: $kind) { ...ShownFields } }
    \(shownCard)
    """)

    public struct ShowCountsResult: Decodable, Sendable {
        public struct Key: Decodable, Sendable {
            public let key: String
        }

        public let movies: [Key]
        public let tv: [Key]
    }

    public static let showCounts = Operation<Empty, ShowCountsResult>(name: "ShowCounts", document: """
    query ShowCounts { movies: shows(kind: "movie") { key } tv: shows(kind: "episode") { key } }
    """)

    public static let shown = Operation<KeyVariables, ShownResult>(name: "Shown", document: """
    query Shown($key: ID!) {
      shown(key: $key) {
        ...ShownFields summary genres runtime directors cast { name as }
        episodes { id season episode title aired summary seconds feed { id } }
      }
    }
    \(shownCard)
    """)
}
