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

public struct PartAddress: Decodable, Sendable, Equatable {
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

public struct Sliced: Decodable, Sendable, Equatable {
    public struct Parts: Decodable, Sendable, Equatable {
        public let count: Int
        public let size: Int
    }

    public static let wholeMost = 4_900 * 1024 * 1024

    public let id: String
    public let parts: Parts

    public static func write(part number: Int, size: Int, of source: URL, to body: URL) throws {
        let reading = try FileHandle(forReadingFrom: source)
        defer { try? reading.close() }

        FileManager.default.createFile(atPath: body.path, contents: nil)
        let writing = try FileHandle(forWritingTo: body)
        defer { try? writing.close() }

        try reading.seek(toOffset: UInt64((number - 1) * size))

        var left = size
        while left > 0, let chunk = try reading.read(upToCount: min(left, 1 << 20)), !chunk.isEmpty {
            try writing.write(contentsOf: chunk)
            left -= chunk.count
        }
    }
}

public enum Opened: Sendable, Equatable {
    case ordinary
    case held(Upload)
    case direct(Ticket)
    case parts(Sliced)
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
        if size > Sliced.wholeMost { asked["parts"] = true }

        let (body, response) = try await send("/uploads/direct", method: "POST",
                                              body: try JSONSerialization.data(withJSONObject: asked), contentType: "application/json")

        switch response.statusCode {
        case 404:
            return .ordinary
        case 201:
            if let sliced = try? JSONDecoder().decode(Sliced.self, from: body) { return .parts(sliced) }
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

    public func part(_ number: Int, of upload: String) async throws -> PartAddress {
        let (body, response) = try await send("/uploads/direct/\(upload)/parts/\(number)", method: "POST")

        return try answer(PartAddress.self, body, response)
    }

    public func abandon(_ upload: String) async {
        _ = try? await send("/uploads/direct/\(upload)", method: "DELETE")
    }

    private struct Offer: Decodable {
        let direct: Bool?
    }
}
