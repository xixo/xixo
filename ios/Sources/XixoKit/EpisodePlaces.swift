public struct EpisodePlaces: Sendable {
    private static let finished = -1.0

    private struct Kept {
        var seconds: Double
        var seen: Set<Double>
    }

    private var held: [String: Kept] = [:]

    public init() {}

    public func last(_ episode: String) -> Double? { held[episode]?.seconds }

    public func start(_ episode: String, told place: Double, done: Bool) -> Double {
        guard let kept = held[episode], kept.seen.contains(done ? Self.finished : place) else { return place }
        return kept.seconds
    }

    public mutating func keep(_ episode: String, at seconds: Double, finished: Bool, told place: Double, done: Bool) {
        let seen = (held[episode]?.seen ?? []).union([done ? Self.finished : place, finished ? Self.finished : seconds])
        held[episode] = Kept(seconds: seconds, seen: seen)
    }
}
