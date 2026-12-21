import Foundation

public struct Hearing: Equatable, Sendable {
    public static let enough = 240.0
    private static let gap = 2.0

    public let key: String
    public let trackId: String?
    public let episodeId: String?
    public let startedAt: Date
    public private(set) var seconds = 0.0
    private var last: Double

    public init(trackId: String? = nil, episodeId: String? = nil, at time: Double = 0, now: Date = Date()) {
        key = UUID().uuidString
        self.trackId = trackId
        self.episodeId = episodeId
        startedAt = now
        last = time
    }

    public var of: String? { episodeId.map { "episode-\($0)" } ?? trackId }

    public mutating func moved(to time: Double) {
        let step = time - last
        if step > 0, step <= Self.gap { seconds += step }
        last = time
    }

    public func counts(length: Double) -> Bool {
        guard seconds > 0 else { return false }
        let half = length.isFinite && length > 0 ? length / 2 : Self.enough
        return seconds >= min(half, Self.enough)
    }

    public func play(length: Double, finished: Bool) -> Operations.PlayVariables {
        Operations.PlayVariables(key: key, trackId: episodeId == nil ? trackId : nil, episodeId: episodeId,
                                 startedAt: startedAt.formatted(.iso8601), seconds: (seconds * 10).rounded() / 10,
                                 length: length.isFinite && length > 0 ? length : nil, finished: finished)
    }
}

extension Operations {
    public struct PlayVariables: Codable, Equatable, Sendable {
        public var key: String
        public var trackId: String?
        public var episodeId: String?
        public var startedAt: String
        public var seconds: Double
        public var length: Double?
        public var finished: Bool
    }

    public struct PlayResult: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public let counted: Bool
        }

        public let recordPlay: Held
    }

    public static let recordPlay = Operation<PlayVariables, PlayResult>(name: "RecordPlay", document: """
    mutation RecordPlay($key: ID!, $trackId: ID, $episodeId: ID, $startedAt: ISO8601DateTime!, $seconds: Float!, $length: Float, $finished: Boolean) {
      recordPlay(input: { key: $key, trackId: $trackId, episodeId: $episodeId, startedAt: $startedAt, seconds: $seconds, length: $length, finished: $finished }) { counted }
    }
    """)
}

public struct PlayLog: Codable, Equatable, Sendable {
    public struct Held: Codable, Equatable, Sendable {
        public let origin: String
        public let play: Operations.PlayVariables
    }

    public static let most = 500

    public private(set) var held: [Held] = []

    public init() {}

    public mutating func keep(_ play: Operations.PlayVariables, for origin: URL) {
        held.removeAll { $0.play.key == play.key }
        held.append(Held(origin: origin.absoluteString, play: play))
        if held.count > Self.most { held.removeFirst(held.count - Self.most) }
    }

    public func waiting(for origin: URL) -> [Operations.PlayVariables] {
        held.filter { $0.origin == origin.absoluteString }.map(\.play)
    }

    public mutating func sent(_ play: Operations.PlayVariables) {
        held.removeAll { $0.play.key == play.key }
    }
}
