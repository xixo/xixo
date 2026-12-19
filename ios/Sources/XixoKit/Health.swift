import Foundation

public struct Health: Decodable, Sendable {
    public struct Check: Decodable, Sendable, Identifiable {
        public let name: String
        public let passing: Bool
        public let detail: String?

        public var id: String { name }

        public var title: String {
            switch name {
            case "database": "Database"
            case "search": "Search"
            case "queue": "Background work"
            case "worker": "Worker"
            case "machines": "Machines"
            case "models": "Model servers"
            default: name
            }
        }

        public var told: String { detail ?? (passing ? "Working" : "Not working") }
    }

    public struct Measure: Decodable, Sendable {
        public struct Point: Decodable, Sendable {
            public let at: Date
            public let value: Double
        }

        public let name: String
        public let label: String?
        public let points: [Point]
    }

    public struct Chart: Sendable, Identifiable {
        public struct Bar: Sendable, Identifiable {
            public let at: Date
            public let value: Double
            public let told: String
            public var id: Date { at }
        }

        public let title: String
        public let total: String
        public let bars: [Bar]
        public var id: String { title }
    }

    public let checks: [Check]
    public let measures: [Measure]

    public static func headline(checks: [Check], problems: Int) -> String {
        if problems > 0 { return "\(problems.formatted()) open \(problems == 1 ? "problem" : "problems")" }
        let failing = checks.filter { !$0.passing }.map(\.title)
        return failing.isEmpty ? "Everything is working" : "Not working: \(failing.joined(separator: ", "))"
    }

    public var charts: [Chart] {
        let finished = summed("finished"), failed = summed("failed"), waiting = summed("queued", "waiting")
        let calls = summed("model_calls")
        var spent: [Date: Double] = [:]
        for measure in measures where measure.name == "model_seconds" {
            let made = measures.first { $0.name == "model_calls" && $0.label == measure.label }
            for point in measure.points {
                spent[point.at, default: 0] += point.value * (made?.points.first { $0.at == point.at }?.value ?? 0)
            }
        }
        let each = spent.compactMap { at, seconds in calls[at].flatMap { $0 > 0 ? (at, seconds / $0) : nil } }
        let made = calls.values.reduce(0, +)

        return [
            Chart(title: "Files analyzed", total: Self.counted(finished.values.reduce(0, +)), bars: Self.bars(finished, Self.counted)),
            Chart(title: "Failures", total: Self.counted(failed.values.reduce(0, +)), bars: Self.bars(failed, Self.counted)),
            Chart(title: "Files waiting", total: waiting.max { $0.key < $1.key }.map { Self.counted($0.value) } ?? "Not counted",
                  bars: Self.bars(waiting, Self.counted)),
            Chart(title: "Time for each model call", total: made > 0 ? Self.lasting(spent.values.reduce(0, +) / made) : "No calls",
                  bars: Self.bars(Dictionary(uniqueKeysWithValues: each), Self.lasting)),
        ]
    }

    private func summed(_ names: String...) -> [Date: Double] {
        measures.filter { names.contains($0.name) }.flatMap(\.points).reduce(into: [:]) { held, point in
            held[point.at, default: 0] += point.value
        }
    }

    private static func bars(_ held: [Date: Double], _ told: (Double) -> String) -> [Chart.Bar] {
        held.sorted { $0.key < $1.key }.map { Chart.Bar(at: $0.key, value: $0.value, told: told($0.value)) }
    }

    static func counted(_ value: Double) -> String {
        Int(value.rounded()).formatted()
    }

    static func lasting(_ seconds: Double) -> String {
        if seconds >= 90 { return "\(Int((seconds / 60).rounded()).formatted()) min" }
        return seconds >= 10 ? "\(Int(seconds.rounded())) s" : "\((seconds * 10).rounded() / 10) s"
    }
}

extension Operations {
    public struct HealthVariables: Encodable, Sendable {
        let days: Int

        public init(days: Int) {
            self.days = days
        }
    }

    public struct HealthResult: Decodable, Sendable {
        public let administrator: Bool
        public let health: Health?
        public let open: [Problem]?
        public let closed: [Problem]?
    }

    public struct MeasuresResult: Decodable, Sendable {
        public let health: Health?
    }

    public static let health = Operation<Empty, HealthResult>(name: "HealthNow", document: """
    query HealthNow {
      administrator
      health { checks { name passing detail } measures { name label points { at value } } }
      open: problems { source screen platform \(problemFields) }
      closed: problems(closed: true) { source screen platform \(problemFields) }
    }
    """)

    public static let measures = Operation<HealthVariables, MeasuresResult>(name: "Measures", document: """
    query Measures($days: Int!) {
      health(days: $days) { checks { name passing detail } measures { name label points { at value } } }
    }
    """)
}

extension Connection {
    public func health() async throws -> Operations.HealthResult {
        do {
            return try await run(Operations.health)
        } catch XixoError.graphQL {
            let held = try await run(Operations.problems)
            return .init(administrator: held.administrator, health: nil, open: held.open, closed: held.closed)
        }
    }
}
