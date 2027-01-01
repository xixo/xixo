import Foundation

public struct Problem: Decodable, Sendable, Identifiable, Hashable {
    public let id: String
    public let kind: String
    public let title: String
    public let cause: String?
    public let advice: String?
    public let explainedBy: String?
    public let errorClass: String?
    public let message: String?
    public let place: String?
    public let version: String?
    public let source: String?
    public let screen: String?
    public let platform: String?
    public let times: Int
    public let firstAt: Date
    public let lastAt: Date
    public let closedAt: Date?

    public var caught: Bool { kind == "error" }

    public var from: String? {
        switch source {
        case "server": "Server"
        case "web": "Web app"
        case "ios": "Phone app"
        default: nil
        }
    }

    public func told(at now: Date = .now, locale: Locale = .current) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.dateTimeStyle = .named
        formatter.locale = locale
        let named = { (date: Date) in formatter.localizedString(for: min(date, now), relativeTo: now) }

        if let closedAt { return "Closed \(named(closedAt))" }
        guard caught else { return "Started \(named(firstAt))" }
        guard times > 1 else { return named(lastAt).prefix(1).uppercased() + named(lastAt).dropFirst() }
        return "\(times.formatted(.number.locale(locale))) times, last \(named(lastAt))"
    }
}

extension Operations {
    static let problemFields = """
    id kind title cause advice explainedBy errorClass message place version times firstAt lastAt closedAt
    """

    public struct ProblemsResult: Decodable, Sendable {
        public let administrator: Bool
        public let open: [Problem]?
        public let closed: [Problem]?
    }

    public static let problems = Operation<Empty, ProblemsResult>(name: "ProblemList", document: """
    query ProblemList {
      administrator
      open: problems { \(problemFields) }
      closed: problems(closed: true) { \(problemFields) }
    }
    """)

    public struct ProblemCount: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public let id: String
        }

        public let administrator: Bool
        public let closable: Bool?
        public let problems: [Held]?

        public var open: Int? { administrator ? problems?.count : nil }
    }

    public static let problemCount = Operation<Empty, ProblemCount>(name: "ProblemCount", document: """
    query ProblemCount { administrator closable problems { id } }
    """)

    public struct CloseTenantVariables: Encodable, Sendable {
        public let confirm: String

        public init(confirm: String) {
            self.confirm = confirm
        }
    }

    public struct CloseTenantResult: Decodable, Sendable {
        public struct Closed: Decodable, Sendable {
            public let closed: Bool
        }

        public let closeTenant: Closed
    }

    public static let closeTenant = Operation<CloseTenantVariables, CloseTenantResult>(name: "CloseTenant", document: """
    mutation CloseTenant($confirm: String!) { closeTenant(input: { confirm: $confirm }) { closed } }
    """)
}
