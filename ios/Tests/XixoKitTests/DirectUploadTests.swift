import Foundation
import Masks
import Testing
@testable import XixoKit

struct DirectUploadTests {
    let fake = Fake()
    let bytes = Data("contents of march".utf8)

    var ticket: [String: Any] {
        ["direct": true, "id": "ticket-1", "method": "PUT", "url": "https://bucket.example.com/files/march.txt?signed",
         "headers": ["content-type": "text/plain", "x-amz-checksum-sha256": "abc="]]
    }

    @Test func aFileGoesStraightToTheStorageAndIsThenReported() async throws {
        fake.on("POST", "xixo.example.com/uploads/direct") { _ in (201, ticket) }
        fake.on("PUT", "bucket.example.com/files/march.txt") { _ in (200, Data()) }
        fake.on("POST", "xixo.example.com/uploads/direct/ticket-1") { _ in (202, ["feed_id": 7, "path": "march.txt", "analysis_id": 3]) }

        let upload = try await Connection.example(fake).upload(bytes, named: "march.txt", type: "text/plain", storage: fake)

        #expect(upload.feedId == 7)
        #expect(upload.duplicate == false)

        let asked = Fake.json(try #require(fake.requests(to: "/uploads/direct").first))
        #expect(asked["path"] as? String == "march.txt")
        #expect(asked["size"] as? Int == 17)
        #expect(asked["sha256"] as? String == Fingerprint.sha256(of: bytes))

        let stored = try #require(fake.requests(to: "/files/march.txt").first)
        #expect(stored.httpBody == bytes)
        #expect(stored.value(forHTTPHeaderField: "content-type") == "text/plain")
        #expect(stored.value(forHTTPHeaderField: "x-amz-checksum-sha256") == "abc=")
        #expect(stored.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(fake.requests(to: "/uploads").isEmpty)
    }

    @Test func aFileTheCatalogHoldsIsNotSentAgain() async throws {
        fake.on("POST", "xixo.example.com/uploads/direct") { _ in (200, ["feed_id": 4, "duplicate": true, "twin": "files/march.txt"]) }

        let upload = try await Connection.example(fake).upload(bytes, named: "march.txt", type: "text/plain", storage: fake)

        #expect(upload.duplicate)
        #expect(upload.path == "files/march.txt")
        #expect(fake.requests(to: "/uploads").isEmpty)
    }

    @Test func storageThatIsNotDirectTakesTheOrdinaryPath() async throws {
        fake.on("POST", "xixo.example.com/uploads/direct") { _ in (200, ["direct": false]) }
        fake.on("POST", "xixo.example.com/uploads") { _ in (202, ["feed_id": 9]) }

        let upload = try await Connection.example(fake).upload(bytes, named: "march.txt", type: "text/plain", storage: fake)

        #expect(upload.feedId == 9)
        #expect(fake.requests(to: "/uploads").count == 1)
    }

    @Test func aServerFromBeforeDirectUploadsTakesTheOrdinaryPath() async throws {
        fake.on("POST", "xixo.example.com/uploads") { _ in (202, ["feed_id": 9]) }

        let upload = try await Connection.example(fake).upload(bytes, named: "march.txt", type: "text/plain", storage: fake)

        #expect(upload.feedId == 9)
    }

    @Test func aRefusalFromTheStorageIsRaisedAndNothingIsReported() async throws {
        fake.on("POST", "xixo.example.com/uploads/direct") { _ in (201, ticket) }
        fake.on("PUT", "bucket.example.com/files/march.txt") { _ in (403, Data()) }

        await #expect(throws: XixoError.self) {
            try await Connection.example(fake).upload(bytes, named: "march.txt", type: "text/plain", storage: fake)
        }
        #expect(fake.requests(to: "/uploads/direct/ticket-1").isEmpty)
    }

    @Test func aFileOverTheLimitForOnePieceAsksToSendParts() async throws {
        fake.on("POST", "xixo.example.com/uploads/direct") { _ in
            (201, ["direct": true, "id": "ticket-2", "parts": ["count": 79, "size": 67_108_864]])
        }

        let opened = try await Connection.example(fake).direct(at: "film.mov", size: Sliced.wholeMost + 1, sha256: nil)

        #expect(opened == .parts(Sliced(id: "ticket-2", parts: .init(count: 79, size: 67_108_864))))
        #expect(Fake.json(try #require(fake.requests(to: "/uploads/direct").first))["parts"] as? Bool == true)
    }

    @Test func aFileThatFitsInOnePieceDoesNotAskForParts() async throws {
        fake.on("POST", "xixo.example.com/uploads/direct") { _ in (201, ticket) }

        let opened = try await Connection.example(fake).direct(at: "march.txt", size: 17, sha256: nil)

        #expect(Fake.json(try #require(fake.requests(to: "/uploads/direct").first))["parts"] == nil)
        guard case .direct = opened else { Issue.record("expected one address"); return }
    }

    @Test func eachPartHasItsOwnAddressAndAnUploadCanBeGivenUp() async throws {
        fake.on("POST", "xixo.example.com/uploads/direct/ticket-2/parts/3") { _ in
            (200, ["method": "PUT", "url": "https://bucket.example.com/files/film.mov?partNumber=3", "headers": [String: String]()])
        }
        fake.on("DELETE", "xixo.example.com/uploads/direct/ticket-2") { _ in (204, Data()) }

        let connection = Connection.example(fake)
        let address = try await connection.part(3, of: "ticket-2")

        #expect(address.request.httpMethod == "PUT")
        #expect(address.request.url?.query == "partNumber=3")

        await connection.abandon("ticket-2")

        #expect(fake.requests(to: "/uploads/direct/ticket-2").last?.httpMethod == "DELETE")
    }

    @Test func aPartIsCutFromItsPlaceInTheFile() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let source = folder.appending(path: "film.mov")
        try Data("0123456789".utf8).write(to: source)

        let cut = try (1...3).map { number in
            let body = folder.appending(path: "part-\(number)")
            try Sliced.write(part: number, size: 4, of: source, to: body)
            return String(decoding: try Data(contentsOf: body), as: UTF8.self)
        }

        #expect(cut == ["0123", "4567", "89"])
    }

    @Test func aRefusalToStartIsRaised() async throws {
        fake.on("POST", "xixo.example.com/uploads/direct") { _ in (422, ["error": "Files is full"]) }

        await #expect(throws: XixoError.self) {
            try await Connection.example(fake).upload(bytes, named: "march.txt", type: "text/plain", storage: fake)
        }
        #expect(fake.requests(to: "/uploads").isEmpty)
    }

    @Test func aFileIsFingerprintedTheSameFromDiskAndFromMemory() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try bytes.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }

        #expect(try Fingerprint.sha256(of: file) == Fingerprint.sha256(of: bytes))
        #expect(Fingerprint.sha256(of: Data()) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    }
}
