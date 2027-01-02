import Foundation
import Testing
@testable import XixoKit

struct PlayableTests {
    let fake = Fake()

    @Test func aFileInDirectStorageIsPlayedFromTheBucketWithNoSignInHeader() async throws {
        fake.on("GET", "xixo.example.com/references/7/address") { _ in
            (200, ["url": "https://bucket.example.com/files/film.mp4?signed", "expires_at": "2040-01-01T06:00:00Z"])
        }

        let playable = try await Connection.example(fake).playable("/references/7/content")

        #expect(playable.url.absoluteString == "https://bucket.example.com/files/film.mp4?signed")
        #expect(playable.headers.isEmpty)
        #expect(playable.options == nil)
        #expect(playable.endsAt == ISO8601DateFormatter().date(from: "2040-01-01T05:55:00Z"))
        #expect(!playable.ended)
    }

    @Test func aFileElsewhereIsPlayedThroughXixoWithTheSignIn() async throws {
        fake.on("GET", "xixo.example.com/references/7/address") { _ in (200, ["url": NSNull(), "expires_at": NSNull()]) }

        let playable = try await Connection.example(fake).playable("/references/7/content")

        #expect(playable.url.absoluteString == "https://xixo.example.com/references/7/content")
        #expect(playable.headers == ["Authorization": "Bearer access-1"])
    }

    @Test func aServerFromBeforeDirectReadsPlaysThroughXixo() async throws {
        let playable = try await Connection.example(fake).playable("/references/7/content")

        #expect(playable.url.absoluteString == "https://xixo.example.com/references/7/content")
        #expect(playable.headers == ["Authorization": "Bearer access-1"])
    }

    @Test func aStreamOrAnEpisodeIsNeverAskedFor() async throws {
        let connection = Connection.example(fake)

        #expect(try await connection.playable("/references/7/stream").url.path == "/references/7/stream")
        #expect(try await connection.playable("/episodes/3/audio").url.path == "/episodes/3/audio")
        #expect(fake.requests(to: "/references/7/address").isEmpty)
    }

    @Test func aTvIsGivenALinkItCanOpenWithNoSignInHeader() async throws {
        fake.on("POST", "xixo.example.com/graphql") { _ in
            (200, ["data": ["castLinks": [["path": "/references/7/content", "url": "/cast/video.mp4?token=signed", "contentType": "video/mp4"]]]])
        }

        let playable = try await Connection.example(fake).castable("/references/7/content")

        #expect(playable.url.absoluteString == "https://xixo.example.com/cast/video.mp4?token=signed")
        #expect(playable.headers.isEmpty)
        #expect(!playable.ended)
    }

    @Test func aFileWithNoLinkForATvIsRefused() async throws {
        fake.on("POST", "xixo.example.com/graphql") { _ in (200, ["data": ["castLinks": []]]) }

        await #expect(throws: XixoError.self) { try await Connection.example(fake).castable("/references/7/content") }
    }
}
