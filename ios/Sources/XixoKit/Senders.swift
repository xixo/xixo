import Foundation

public struct Sender: Decodable, Hashable, Identifiable, Sendable {
    public let address: String
    public let name: String?
    public let messages: Int
    public let latestAt: Date

    public init(address: String, name: String?, messages: Int = 0, latestAt: Date = .distantPast) {
        self.address = address
        self.name = name
        self.messages = messages
        self.latestAt = latestAt
    }

    public var id: String { address }

    public var shown: String { name ?? address }

    public var initials: String { Monogram.letters(name: name, address: address) }

    public var shade: Int { Monogram.shade(address) }

    public static func == (one: Sender, other: Sender) -> Bool { one.address == other.address }

    public func hash(into hasher: inout Hasher) { hasher.combine(address) }
}

public enum Monogram {
    public static let shades = 10

    public static func letters(name: String?, address: String?) -> String {
        let held = (name ?? address ?? "").split(separator: "@").first.map(String.init) ?? ""
        let words = held.split(whereSeparator: { " ._-".contains($0) })
            .map { $0.filter { $0.isLetter || $0.isNumber } }
            .filter { !$0.isEmpty }
        let picked = words.count > 1 ? [words[0], words[words.count - 1]] : words
        let letters = picked.compactMap(\.first).map(String.init).joined().uppercased()
        return letters.isEmpty ? "?" : letters
    }

    public static func shade(_ seed: String) -> Int {
        var sum: UInt64 = 5381
        for scalar in seed.lowercased().unicodeScalars { sum = (sum &* 33) &+ UInt64(scalar.value) }
        return Int(sum % UInt64(shades))
    }
}

extension Row.Email {
    public var author: Sender? {
        senderAddress.map { Sender(address: $0.lowercased(), name: sender == $0 ? nil : sender) }
    }

    public var shade: Int { Monogram.shade(senderAddress ?? sender ?? "") }
}

extension Operations {
    public struct SendersResult: Decodable, Sendable {
        public let senders: [Sender]
    }

    public static let senders = Operation<Empty, SendersResult>(name: "Senders", document: """
    query Senders { senders { address name messages latestAt } }
    """)

    public struct MailVariables: Encodable, Sendable {
        public var sender: String?
        public var after: String?
        public var limit: Int

        public init(sender: String? = nil, after: String? = nil, limit: Int = 50) {
            self.sender = sender
            self.after = after
            self.limit = limit
        }
    }

    public struct MailResult: Decodable, Sendable {
        public let feeds: Page
    }

    public static let inbox = Operation<MailVariables, MailResult>(name: "Inbox", document: """
    query Inbox($after: ID, $limit: Int) {
      feeds(slice: { kind: "email" }, topLevel: true, asked: false, after: $after, limit: $limit) {
        hasMore nextCursor total
        nodes { ...Row }
      }
    }
    \(row)
    """)

    public static let fromSender = Operation<MailVariables, MailResult>(name: "FromSender", document: """
    query FromSender($sender: String!, $after: ID, $limit: Int) {
      feeds(sender: $sender, topLevel: true, asked: false, after: $after, limit: $limit) {
        hasMore nextCursor total
        nodes { ...Row }
      }
    }
    \(row)
    """)
}

extension Operations {
    public struct CheckMailResult: Decodable, Sendable {
        public struct Started: Decodable, Sendable {
            public let id: String
            public let status: String
        }

        public struct Payload: Decodable, Sendable {
            public let runs: [Started]
        }

        public let checkMail: Payload
    }

    public static let checkMail = Operation<Empty, CheckMailResult>(name: "CheckMail", document: """
    mutation CheckMail { checkMail(input: {}) { runs { id status } } }
    """)

    public struct RunStateResult: Decodable, Sendable {
        public let run: CheckMailResult.Started?
    }

    public static let runState = Operation<ResourceVariables, RunStateResult>(name: "RunState", document: """
    query RunState($id: ID!) { run(id: $id) { id status } }
    """)
}

extension Connection {
    public func checkMail(waiting seconds: Int = 20) async {
        guard var open = try? await run(Operations.checkMail).checkMail.runs.map(\.id), !open.isEmpty else { return }

        for _ in 0..<seconds where !open.isEmpty {
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return }
            var still: [String] = []
            for id in open {
                let status = try? await run(Operations.runState, .init(id: id)).run?.status
                if status == "queued" || status == "running" { still.append(id) }
            }
            open = still
        }
    }
}

public enum MailLine: Identifiable, Sendable {
    case message(Row)
    case bundle(Sender, [Row])

    public var id: String {
        switch self {
        case .message(let row): row.id
        case .bundle(let sender, let rows): "bundle \(sender.address) \(rows.first?.id ?? "")"
        }
    }

    public static func digest(_ rows: [Row]) -> [MailLine] {
        var personal: [MailLine] = []
        var order: [String] = []
        var held: [String: [Row]] = [:]

        for row in rows {
            guard row.email?.bulk == true, let address = row.email?.author?.address else {
                personal.append(.message(row))
                continue
            }
            if held[address] == nil { order.append(address) }
            held[address, default: []].append(row)
        }

        return personal + order.compactMap { address in
            guard let bundled = held[address], let first = bundled.first else { return nil }
            if bundled.count == 1 { return .message(first) }
            return .bundle(Sender(address: address, name: first.email?.author?.name, messages: bundled.count), bundled)
        }
    }
}
