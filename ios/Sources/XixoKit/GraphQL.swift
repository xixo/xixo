import Foundation
import Masks

public struct Operation<Variables: Encodable & Sendable, Result: Decodable & Sendable>: Sendable {
    public let name: String
    public let document: String

    public init(name: String, document: String) {
        self.name = name
        self.document = document
    }
}

public struct Empty: Encodable, Sendable {
    public init() {}
}

struct Envelope<Result: Decodable>: Decodable {
    struct Failure: Decodable {
        let message: String
    }

    let data: Result?
    let errors: [Failure]?
}

struct Request<Variables: Encodable>: Encodable {
    let query: String
    let variables: Variables
    let operationName: String
}

enum GraphQLJSON {
    static let encoder = JSONEncoder()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let plain = ISO8601DateFormatter()
            let fractional = ISO8601DateFormatter()
            fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

            guard let date = plain.date(from: text) ?? fractional.date(from: text) else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "\(text) is not a timestamp"))
            }

            return date
        }
        return decoder
    }()
}

extension Connection {
    public func run<V, R>(_ operation: Operation<V, R>, _ variables: V) async throws -> R {
        let body = try GraphQLJSON.encoder.encode(Request(query: operation.document, variables: variables, operationName: operation.name))
        let (data, response) = try await send("/graphql", method: "POST", body: body, contentType: "application/json")

        guard (200..<300).contains(response.statusCode) else {
            throw XixoError.unexpectedStatus(response.statusCode, String(decoding: data.prefix(200), as: UTF8.self))
        }

        let envelope: Envelope<R>
        do {
            envelope = try GraphQLJSON.decoder.decode(Envelope<R>.self, from: data)
        } catch {
            throw XixoError.decoding(String(describing: error))
        }

        if let errors = envelope.errors, !errors.isEmpty {
            throw XixoError.graphQL(errors.map(\.message))
        }

        guard let result = envelope.data else { throw XixoError.noData }

        return result
    }

    public func run<R>(_ operation: Operation<Empty, R>) async throws -> R {
        try await run(operation, Empty())
    }
}
