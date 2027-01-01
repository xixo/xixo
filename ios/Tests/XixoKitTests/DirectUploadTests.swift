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
