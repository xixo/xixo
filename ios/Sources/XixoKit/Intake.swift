import Foundation
import Masks

public struct Part: Sendable {
    public let name: String
    public let filename: String?
    public let contentType: String?
    public let data: Data

    public init(name: String, value: String) {
        self.name = name
        self.filename = nil
        self.contentType = nil
        self.data = Data(value.utf8)
    }

    public init(name: String, filename: String, contentType: String, data: Data) {
        self.name = name
        self.filename = filename
        self.contentType = contentType
        self.data = data
    }
}

public struct Multipart: Sendable {
    public let boundary: String
    public let parts: [Part]

    public init(parts: [Part], boundary: String = "xixo-\(UUID().uuidString)") {
        self.parts = parts
        self.boundary = boundary
    }

    public var contentType: String {
        "multipart/form-data; boundary=\(boundary)"
    }

    public var body: Data {
        var body = Data()

        for part in parts {
            body.append(Data("--\(boundary)\r\n".utf8))
            var disposition = "Content-Disposition: form-data; name=\"\(quoted(part.name))\""
            if let filename = part.filename { disposition += "; filename=\"\(quoted(filename))\"" }
            body.append(Data("\(disposition)\r\n".utf8))
            if let contentType = part.contentType { body.append(Data("Content-Type: \(contentType)\r\n".utf8)) }
            body.append(Data("\r\n".utf8))
            body.append(part.data)
            body.append(Data("\r\n".utf8))
        }

        body.append(Data("--\(boundary)--\r\n".utf8))

        return body
    }

    public func write(file name: String, filename: String, contentType: String, from source: URL, to destination: URL) throws {
        FileManager.default.createFile(atPath: destination.path, contents: nil)
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }

        for part in parts {
            try output.write(contentsOf: header(name: part.name, filename: part.filename, contentType: part.contentType))
            try output.write(contentsOf: part.data)
            try output.write(contentsOf: Data("\r\n".utf8))
        }

        try output.write(contentsOf: header(name: name, filename: filename, contentType: contentType))
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        while let chunk = try input.read(upToCount: 1 << 20), !chunk.isEmpty {
            try output.write(contentsOf: chunk)
        }
        try output.write(contentsOf: Data("\r\n--\(boundary)--\r\n".utf8))
    }

    private func header(name: String, filename: String?, contentType: String?) -> Data {
        var disposition = "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(quoted(name))\""
        if let filename { disposition += "; filename=\"\(quoted(filename))\"" }
        disposition += "\r\n"
        if let contentType { disposition += "Content-Type: \(contentType)\r\n" }
        return Data((disposition + "\r\n").utf8)
    }

    private func quoted(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
    }
}

public struct Upload: Decodable, Sendable, Equatable {
    public let feedId: Int
    public let duplicate: Bool
    public let path: String?
    public let analysisId: Int?

    public var id: String { String(feedId) }

    enum CodingKeys: String, CodingKey {
        case feedId = "feed_id"
        case duplicate
        case path
        case twin
        case analysisId = "analysis_id"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        feedId = try container.decode(Int.self, forKey: .feedId)
        duplicate = try container.decodeIfPresent(Bool.self, forKey: .duplicate) ?? false
        path = try container.decodeIfPresent(String.self, forKey: .path)
            ?? container.decodeIfPresent(String.self, forKey: .twin)
        analysisId = try container.decodeIfPresent(Int.self, forKey: .analysisId)
    }
}

public struct Shared: Decodable, Sendable, Equatable {
    public let shared: String
    public let feedId: Int?
    public let kept: Int?
    public let twins: Int?
    public let refused: Int?

    enum CodingKeys: String, CodingKey {
        case shared, kept, twins, refused
        case feedId = "feed_id"
    }

    public var id: String? { feedId.map(String.init) }

    public var told: String {
        switch shared {
        case "kept": "Kept in xixo."
        case "twin": "Already in xixo."
        case "note": "Kept as a note."
        case "download": "xixo is downloading it."
        case "page": "xixo is taking a snapshot of the page."
        case "files": Self.tally([(kept, "kept"), (twins, "already there"), (refused, "refused")])
        case "nothing": "There was nothing to share."
        default: "xixo could not keep it."
        }
    }

    public var failed: Bool {
        shared == "refused" || shared == "nothing" || shared == "denied"
    }

    static func tally(_ counts: [(Int?, String)]) -> String {
        var parts: [String] = []
        for (count, word) in counts {
            if let count, count > 0 { parts.append("\(count) \(word)") }
        }
        return parts.joined(separator: ", ") + "."
    }
}

extension Shared {
    public init(redirectedTo location: String) {
        let parts = URLComponents(string: location)
        let query = Dictionary((parts?.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
        let item = parts?.path.split(separator: "/").last.flatMap { Int($0) }

        shared = query["shared"] ?? (item == nil ? "refused" : "kept")
        feedId = item
        kept = query["kept"].flatMap(Int.init)
        twins = query["twins"].flatMap(Int.init)
        refused = query["refused"].flatMap(Int.init)
    }
}

final class Unredirected: NSObject, URLSessionTaskDelegate, Sendable {
    static let session = URLSession(configuration: .default, delegate: Unredirected(), delegateQueue: nil)

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        nil
    }
}

public struct Outgoing: Sendable {
    public var files: [Part] = []
    public var text: String?
    public var url: URL?
    public var title: String?

    public init(files: [Part] = [], text: String? = nil, url: URL? = nil, title: String? = nil) {
        self.files = files
        self.text = text
        self.url = url
        self.title = title
    }

    public static func file(_ data: Data, named filename: String, type contentType: String) -> Part {
        Part(name: "files[]", filename: filename, contentType: contentType, data: data)
    }

    public var isEmpty: Bool {
        files.isEmpty && (text?.isEmpty ?? true) && url == nil && (title?.isEmpty ?? true)
    }

    var parts: [Part] {
        var parts = files
        if let title, !title.isEmpty { parts.append(Part(name: "title", value: title)) }
        if let text, !text.isEmpty { parts.append(Part(name: "text", value: text)) }
        if let url { parts.append(Part(name: "url", value: url.absoluteString)) }
        return parts
    }
}

extension Connection {
    public func upload(_ data: Data, named filename: String, type contentType: String, at path: String? = nil,
                       into resource: String? = nil, storage: Transport = URLSessionTransport()) async throws -> Upload {
        switch try await direct(at: path ?? filename, size: data.count, sha256: Fingerprint.sha256(of: data), into: resource) {
        case .held(let upload):
            return upload
        case .direct(let ticket):
            var request = ticket.request
            request.httpBody = data

            let (_, stored) = try await storage.send(request)
            guard (200..<300).contains(stored.statusCode) else {
                throw XixoError.unexpectedStatus(stored.statusCode, "The storage refused the upload.")
            }

            return try await arrived(ticket.id)
        case .parts(let sliced):
            await abandon(sliced.id)
        case .ordinary:
            break
        }

        var parts = [Part(name: "file", filename: filename, contentType: contentType, data: data)]
        if let path { parts.append(Part(name: "path", value: path)) }
        if let resource { parts.append(Part(name: "resource", value: resource)) }
        let form = Multipart(parts: parts)

        let (body, response) = await session.isDPoP
            ? try await post(form, to: "/uploads")
            : try await send("/uploads", method: "POST", body: form.body, contentType: form.contentType)

        return try answer(Upload.self, body, response)
    }

    public func share(_ outgoing: Outgoing) async throws -> Shared {
        let (body, response) = try await post(Multipart(parts: outgoing.parts), to: "/share")

        if response.statusCode == 303, let location = response.value(forHTTPHeaderField: "Location") {
            return Shared(redirectedTo: location)
        }

        return try answer(Shared.self, body, response)
    }

    private func post(_ form: Multipart, to path: String) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url(at: path))
        request.httpMethod = "POST"
        request.httpBody = form.body
        request.setValue(form.contentType, forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(try await authorization(for: "POST", path), forHTTPHeaderField: "Authorization")

        let (body, response) = try await Unredirected.session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw MasksError.notHTTP }

        return (body, response)
    }

    func answer<T: Decodable>(_ type: T.Type, _ body: Data, _ response: HTTPURLResponse) throws -> T {
        guard (200..<300).contains(response.statusCode) else {
            let error = (try? JSONDecoder().decode([String: String].self, from: body))?["error"]
            throw XixoError.unexpectedStatus(response.statusCode, error ?? String(decoding: body.prefix(200), as: UTF8.self))
        }

        do {
            return try JSONDecoder().decode(type, from: body)
        } catch {
            throw XixoError.decoding(String(describing: error))
        }
    }
}
