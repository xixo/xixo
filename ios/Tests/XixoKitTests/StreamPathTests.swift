import Testing
@testable import XixoKit

@Suite struct StreamPathTests {
    private func media(_ contentUrl: String, _ contentType: String) -> Media {
        Media(id: "1", contentUrl: contentUrl, thumbnailUrl: nil, hiresUrl: nil, filename: "movie", contentType: contentType, gone: false)
    }

    @Test func aMatroskaFileOnAReferenceHasAPlaylist() {
        #expect(media("/references/42/content", "video/x-matroska").streamPath == "/references/42/stream")
        #expect(media("/references/42/content", "video/x-msvideo").streamPath == "/references/42/stream")
    }

    @Test func aFileThePhoneOpensHasNone() {
        #expect(media("/references/42/content", "video/mp4").streamPath == nil)
        #expect(media("/references/42/content", "audio/mpeg").streamPath == nil)
    }

    @Test func onlyAReferencesOwnContentHasOne() {
        #expect(media("/feeds/42/content", "video/x-matroska").streamPath == nil)
        #expect(media("/references/42/content/extra", "video/x-matroska").streamPath == nil)
        #expect(media("/references/4x/content", "video/x-matroska").streamPath == nil)
        #expect(media("https://elsewhere.example/references/42/content", "video/x-matroska").streamPath == nil)
    }
}
