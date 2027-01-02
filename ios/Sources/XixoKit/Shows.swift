import Foundation

public struct Shown: Decodable, Identifiable, Hashable, Sendable {
    public struct Fact: Identifiable, Hashable, Sendable {
        public let name: String
        public let value: String

        public var id: String { name }
    }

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

    public var facts: String {
        [year.map(String.init), Self.minutes(runtime), movie || count == 0 ? nil : (count == 1 ? "1 episode" : "\(count) episodes")]
            .compactMap { $0 }.joined(separator: " · ")
    }

    public var information: [Fact] {
        var held: [Fact] = []
        if let genres, !genres.isEmpty { held.append(Fact(name: genres.count == 1 ? "Genre" : "Genres", value: genres.prefix(4).joined(separator: ", "))) }
        if let directors, !directors.isEmpty { held.append(Fact(name: "Directed by", value: directors.joined(separator: ", "))) }
        if let year { held.append(Fact(name: "Released", value: String(year))) }
        if let length = Self.minutes(runtime) { held.append(Fact(name: "Runtime", value: length)) }
        if found { held.append(Fact(name: "Details from", value: movie ? "Wikidata and Wikipedia" : "TVmaze, CC BY-SA")) }
        return held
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

    public struct FramesResult: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public struct Kept: Decodable, Sendable {
                public let id: String
                public let role: String
                public let contentUrl: String
                public let at: Double?
            }

            public let references: [Kept]
        }

        public let feed: Held?

        public var frames: [Frame] {
            (feed?.references ?? [])
                .compactMap { kept in kept.role == "frame" ? kept.at.map { Frame(id: kept.id, path: kept.contentUrl, seconds: $0) } : nil }
                .sorted { $0.seconds < $1.seconds }
        }
    }

    public static let frames = Operation<IdVariables, FramesResult>(name: "Frames", document: """
    query Frames($id: ID!) { feed(id: $id) { references { id role contentUrl at } } }
    """)

    public struct WatchesVariables: Codable, Equatable, Sendable {
        public var feedIds: [String]

        public init(feedIds: [String]) {
            self.feedIds = feedIds
        }
    }

    public struct WatchesResult: Decodable, Sendable {
        public let watches: [Watch]
    }

    public static let watches = Operation<WatchesVariables, WatchesResult>(name: "Watches", document: """
    query Watches($feedIds: [ID!]!) { watches(feedIds: $feedIds) { feedId seconds length finished at } }
    """)

    public struct WatchVariables: Codable, Equatable, Sendable {
        public var feedId: String
        public var seconds: Double
        public var length: Double?
        public var finished: Bool

        public init(feedId: String, seconds: Double, length: Double? = nil, finished: Bool = false) {
            self.feedId = feedId
            self.seconds = seconds
            self.length = length
            self.finished = finished
        }
    }

    public struct WatchResult: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public let watch: Watch
        }

        public let keepWatch: Held
    }

    public static let keepWatch = Operation<WatchVariables, WatchResult>(name: "KeepWatch", document: """
    mutation KeepWatch($feedId: ID!, $seconds: Float!, $length: Float, $finished: Boolean) {
      keepWatch(input: { feedId: $feedId, seconds: $seconds, length: $length, finished: $finished }) {
        watch { feedId seconds length finished at }
      }
    }
    """)
}

public struct Watch: Decodable, Hashable, Sendable {
    public let feedId: String
    public let seconds: Double
    public let length: Double?
    public let finished: Bool
    public let at: Date?

    public init(feedId: String, seconds: Double, length: Double? = nil, finished: Bool = false, at: Date? = nil) {
        self.feedId = feedId
        self.seconds = seconds
        self.length = length
        self.finished = finished
        self.at = at
    }

    public var share: Double {
        guard let length, length > 0 else { return 0 }
        return min(max(seconds / length, 0), 1)
    }

    public var started: Bool { !finished && seconds >= 5 }

    public var left: String? {
        guard started, let length, length > seconds else { return nil }
        return Shown.minutes(max(Int(((length - seconds) / 60).rounded()), 1)).map { "\($0) left" }
    }

    public static func next(of episodes: [Shown.Episode], given watches: [String: Watch]) -> Shown.Episode? {
        let seen = episodes.compactMap { episode in watches[episode.feed.id].map { (episode, $0) } }
        guard let latest = seen.max(by: { ($0.1.at ?? .distantPast) < ($1.1.at ?? .distantPast) }) else { return episodes.first }
        if !latest.1.finished { return latest.0 }
        guard let place = episodes.firstIndex(of: latest.0) else { return episodes.first }

        return episodes[(place + 1)...].first { watches[$0.feed.id]?.finished != true } ?? episodes.first
    }
}

public struct Frame: Identifiable, Hashable, Sendable {
    public let id: String
    public let path: String
    public let seconds: Double

    public init(id: String, path: String, seconds: Double) {
        self.id = id
        self.path = path
        self.seconds = seconds
    }

    public var clock: String {
        let total = Int(max(0, seconds))
        let hours = total / 3600, minutes = total % 3600 / 60, rest = total % 60

        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
    }
}
