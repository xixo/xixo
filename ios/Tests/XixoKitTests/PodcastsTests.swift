import Foundation
import Testing
@testable import XixoKit

@Suite struct PodcastsTests {
    private func episode(_ more: String) throws -> Episode {
        let body = """
        {"id":"7","podcastId":"1","title":"Tea","description":null,"publishedAt":null,"error":null,\(more)}
        """
        return try JSONDecoder().decode(Episode.self, from: Data(body.utf8))
    }

    @Test func aLinkIsToldApartFromAName() {
        for link in ["https://tea.example/feed", "tea.example/feed", "feed://tea.example", "podcasts.apple.com/us/podcast/id1"] {
            #expect(FoundPodcast.isLink(link))
        }
        for name in ["tea", "tea time", "Dr. Tea", "99% tea"] {
            #expect(!FoundPodcast.isLink(name))
        }
    }

    @Test func aSavedEpisodePlaysItsFile() throws {
        let held = try episode("""
        "seconds":3600,"state":"saved","place":600,"finished":false,"playUrl":"/references/2/content",
        "audio":{"id":"2","filename":"a.mp3","contentType":"audio/mpeg","contentUrl":"/references/2/content"}
        """)

        #expect(held.standing == .saved)
        #expect(held.media.contentUrl == "/references/2/content")
        #expect(held.listened == "50 min left")
    }

    @Test func anEpisodeThatIsNotSavedStreams() throws {
        let held = try episode(#""seconds":3900,"state":"listed","place":0,"finished":false,"playUrl":"/episodes/1/audio","audio":null"#)

        #expect(held.media.contentUrl == "/episodes/1/audio")
        #expect(held.listened == "1 hr 5 min")
    }

    @Test func aRefusedFollowSaysWhyInTheServersWords() async throws {
        let fake = Fake()
        fake.on("POST", "xixo.example.com/graphql") { _ in
            (200, ["data": ["followPodcast": NSNull()], "errors": [["message": "That address is not a public one."]]])
        }

        await #expect(throws: XixoError.graphQL(["That address is not a public one."])) {
            try await Connection.example(fake).run(Operations.followPodcast, .init(address: "http://10.0.0.1"))
        }
    }

    @Test func progressReadsPlainly() throws {
        #expect(try episode(#""seconds":60,"state":"saved","place":0,"finished":true,"playUrl":"/episodes/1/audio","audio":null"#).listened == "Finished")
        #expect(try episode(#""seconds":null,"state":"saved","place":120,"finished":false,"playUrl":"/episodes/1/audio","audio":null"#).listened == "2 min in")
        #expect(try episode(#""seconds":null,"state":"new","place":0,"finished":false,"playUrl":"/episodes/1/audio","audio":null"#).standing == .listed)
        #expect(Episode.spoken(20) == "1 min")
        #expect(Episode.spoken(7200) == "2 hr")
    }
}
