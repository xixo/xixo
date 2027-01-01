import CryptoKit
import Foundation
import Masks

public struct Ticket: Decodable, Sendable, Equatable {
    public let id: String
    public let url: URL
    public let method: String
    public let headers: [String: String]

    public var request: URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        return request
    }
}

public enum Opened: Sendable, Equatable {
    case ordinary
    case held(Upload)
    case direct(Ticket)
}

public enum Fingerprint {
    public static func sha256(of data: Data) -> String {
        hex(SHA256.hash(data: data))
    }

    public static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }

        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hex(hasher.finalize())
    }

    private static func hex(_ digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }
}

extension Connection {
    public func direct(at path: String, size: Int, sha256: String?, into resource: String? = nil) async throws -> Opened {
        var asked: [String: Any] = ["path": path, "size": size]
        if let sha256 { asked["sha256"] = sha256 }
        if let resource { asked["resource"] = resource }

        let (body, response) = try await send("/uploads/direct", method: "POST",
                                              body: try JSONSerialization.data(withJSONObject: asked), contentType: "application/json")

        switch response.statusCode {
        case 404:
            return .ordinary
        case 201:
            return .direct(try answer(Ticket.self, body, response))
        case 200 where (try? JSONDecoder().decode(Offer.self, from: body))?.direct == false:
            return .ordinary
        default:
            return .held(try answer(Upload.self, body, response))
        }
    }

    public func arrived(_ ticket: String) async throws -> Upload {
        let (body, response) = try await send("/uploads/direct/\(ticket)", method: "POST")

        return try answer(Upload.self, body, response)
    }

    private struct Offer: Decodable {
        let direct: Bool?
    }
}
