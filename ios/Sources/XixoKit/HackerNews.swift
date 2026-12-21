import Foundation
import Observation

public enum HackerNews {
    public static let api = URL(string: "https://hacker-news.firebaseio.com/v0/")!
    public static let site = URL(string: "https://news.ycombinator.com/")!
    public static let page = 30
    public static let mostComments = 400

    public enum List: String, CaseIterable, Identifiable, Sendable {
        case top, new, best, ask, show

        public var id: String { rawValue }

        public var name: String {
            switch self {
            case .top: "Top"
            case .new: "New"
            case .best: "Best"
            case .ask: "Ask"
            case .show: "Show"
            }
        }

        var path: String { "\(rawValue)stories.json" }
    }

    public struct Item: Decodable, Identifiable, Hashable, Sendable {
        public let id: Int
        public let type: String?
        public let by: String?
        public let time: Int?
        public let title: String?
        public let url: String?
        public let score: Int?
        public let descendants: Int?
        public let kids: [Int]?
        public let text: String?
        public let deleted: Bool?
        public let dead: Bool?

        public init(id: Int, type: String? = "story", by: String? = nil, time: Int? = nil, title: String? = nil, url: String? = nil,
                    score: Int? = nil, descendants: Int? = nil, kids: [Int]? = nil, text: String? = nil,
                    deleted: Bool? = nil, dead: Bool? = nil) {
            self.id = id
            self.type = type
            self.by = by
            self.time = time
            self.title = title
            self.url = url
            self.score = score
            self.descendants = descendants
            self.kids = kids
            self.text = text
            self.deleted = deleted
            self.dead = dead
        }

        public var gone: Bool { deleted == true || dead == true }

        public var posted: Date? { time.map { Date(timeIntervalSince1970: TimeInterval($0)) } }

        public var discussion: URL { HackerNews.discussion(id) }

        public var link: URL {
            guard let url, let held = URL(string: url), ["http", "https"].contains(held.scheme?.lowercased() ?? "") else { return discussion }
            return held
        }

        public var site: String? {
            guard url != nil, let host = link.host() else { return nil }
            return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        }

        public var comments: Int { descendants ?? 0 }
    }

    public struct Comment: Identifiable, Sendable {
        public let item: Item
        public let replies: [Comment]

        public init(item: Item, replies: [Comment]) {
            self.item = item
            self.replies = replies
        }

        public var id: Int { item.id }

        public var count: Int { replies.reduce(1) { $0 + $1.count } }
    }

    public static func tree(_ ids: [Int], from found: [Int: Item]) -> [Comment] {
        ids.compactMap { id in
            found[id].map { Comment(item: $0, replies: tree($0.kids ?? [], from: found)) }
        }
    }

    public static func discussion(_ id: Int) -> URL {
        site.appending(path: "item").appending(queryItems: [URLQueryItem(name: "id", value: String(id))])
    }

    public static func story(from url: URL) -> Int? {
        guard url.host()?.lowercased() == site.host(), url.path() == "/item" else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "id" }?.value.flatMap(Int.init)
    }

    public static func markdown(_ html: String) -> String {
        var text = html
        text = text.replacingOccurrences(of: "<p>", with: "\n\n", options: .caseInsensitive)
        text = text.replacingOccurrences(of: "</p>", with: "", options: .caseInsensitive)
        text = text.replacingOccurrences(of: #"<br\s*/?>"#, with: "\n", options: [.regularExpression, .caseInsensitive])

        var said = ""
        var rest = text[...]
        while let open = rest.range(of: #"<a\s[^>]*href="([^"]*)"[^>]*>(.*?)</a>|<i>(.*?)</i>|<[^>]+>"#, options: [.regularExpression, .caseInsensitive]) {
            said += escaped(entities(String(rest[..<open.lowerBound])))
            let tag = String(rest[open])
            if let link = tag.firstMatch(of: /(?i)<a\s[^>]*href="([^"]*)"[^>]*>(.*?)<\/a>/) {
                let address = entities(String(link.1))
                let shown = escaped(entities(String(link.2).replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)))
                said += URL(string: address).map { "[\(shown)](\($0.absoluteString.replacingOccurrences(of: ")", with: "%29")))" } ?? shown
            } else if let lean = tag.firstMatch(of: /(?i)<i>(.*?)<\/i>/) {
                let shown = escaped(entities(String(lean.1)))
                said += shown.isEmpty ? "" : "*\(shown)*"
            }
            rest = rest[open.upperBound...]
        }
        said += escaped(entities(String(rest)))
        return said.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func entities(_ text: String) -> String {
        var said = text
        for (code, plain) in [("&quot;", "\""), ("&#x27;", "'"), ("&#39;", "'"), ("&#x2F;", "/"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " ")] {
            said = said.replacingOccurrences(of: code, with: plain)
        }
        said = said.replacing(/&#x([0-9a-fA-F]+);/) { match in
            UInt32(match.1, radix: 16).flatMap(Unicode.Scalar.init).map { String($0) } ?? String(match.0)
        }
        said = said.replacing(/&#([0-9]+);/) { match in
            UInt32(match.1).flatMap(Unicode.Scalar.init).map { String($0) } ?? String(match.0)
        }
        return said.replacingOccurrences(of: "&amp;", with: "&")
    }

    static func escaped(_ text: String) -> String {
        var said = ""
        for character in text {
            if "\\`*_[]<>#".contains(character) { said.append("\\") }
            said.append(character)
        }
        return said
    }

    public struct Reader: Sendable {
        let session: URLSession

        public init(session: URLSession = .shared) {
            self.session = session
        }

        public func ids(_ list: List) async throws -> [Int] {
            try await fetched([Int].self, list.path)
        }

        public func item(_ id: Int) async throws -> Item? {
            try await fetched(Item?.self, "item/\(id).json")
        }

        public func items(_ ids: [Int]) async -> [Item] {
            let found = await withTaskGroup(of: (Int, Item?).self) { group in
                for (place, id) in ids.enumerated() {
                    group.addTask { (place, try? await item(id)) }
                }
                var held: [(Int, Item)] = []
                for await (place, item) in group {
                    if let item { held.append((place, item)) }
                }
                return held
            }
            return found.sorted { $0.0 < $1.0 }.map(\.1).filter { !$0.gone }
        }

        public func thread(_ story: Item, most: Int = HackerNews.mostComments,
                           each: @Sendable ([Comment]) async -> Void = { _ in }) async -> [Comment] {
            var found: [Int: Item] = [:]
            var level = story.kids ?? []
            var budget = most
            while !level.isEmpty, budget > 0 {
                let wanted = Array(level.prefix(budget))
                budget -= wanted.count
                let items = await items(wanted)
                for item in items { found[item.id] = item }
                level = items.flatMap { $0.kids ?? [] }
                if !level.isEmpty { await each(HackerNews.tree(story.kids ?? [], from: found)) }
            }
            return HackerNews.tree(story.kids ?? [], from: found)
        }

        private func fetched<T: Decodable>(_ type: T.Type, _ path: String) async throws -> T {
            var request = URLRequest(url: api.appending(path: path))
            request.timeoutInterval = 20
            let (data, response) = try await session.data(for: request)
            guard let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status) else {
                throw XixoError.unexpectedStatus((response as? HTTPURLResponse)?.statusCode ?? 0, "Hacker News did not answer.")
            }
            return try JSONDecoder().decode(type, from: data)
        }
    }

    @MainActor
    @Observable
    public final class Marks {
        public static let shared = Marks()

        static let most = 2000

        @ObservationIgnored private let defaults: UserDefaults
        private var openedIds: [Int]
        private var keptIds: [Int]

        public init(defaults: UserDefaults = .standard) {
            self.defaults = defaults
            openedIds = defaults.array(forKey: "news.opened") as? [Int] ?? []
            keptIds = defaults.array(forKey: "news.kept") as? [Int] ?? []
        }

        public func opened(_ id: Int) -> Bool { openedIds.contains(id) }
        public func kept(_ id: Int) -> Bool { keptIds.contains(id) }

        public func open(_ id: Int) {
            openedIds = Self.added(id, to: openedIds)
            defaults.set(openedIds, forKey: "news.opened")
        }

        public func keep(_ id: Int) {
            keptIds = Self.added(id, to: keptIds)
            defaults.set(keptIds, forKey: "news.kept")
        }

        public var list: List {
            get { defaults.string(forKey: "news.list").flatMap(List.init) ?? .top }
            set { defaults.set(newValue.rawValue, forKey: "news.list") }
        }

        public func stopped(in list: List) -> Int? {
            defaults.object(forKey: "news.stopped.\(list.rawValue)") as? Int
        }

        public func stop(at id: Int?, in list: List) {
            defaults.set(id, forKey: "news.stopped.\(list.rawValue)")
        }

        static func added(_ id: Int, to held: [Int]) -> [Int] {
            Array(([id] + held.filter { $0 != id }).prefix(most))
        }
    }
}

extension Operations {
    public struct SnapshotVariables: Encodable, Sendable {
        public var url: String

        public init(url: String) {
            self.url = url
        }
    }

    public struct SnapshotResult: Decodable, Sendable {
        public struct Kept: Decodable, Sendable {
            public struct Run: Decodable, Sendable {
                public let id: String
            }

            public let run: Run
        }

        public let snapshotUrl: Kept
    }

    public static let snapshotUrl = Operation<SnapshotVariables, SnapshotResult>(name: "SnapshotUrl", document: """
    mutation SnapshotUrl($url: String!) { snapshotUrl(input: { url: $url }) { run { id } } }
    """)
}
