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

    @Test func aVideoThePhoneOpensHasOneTooButDoesNotNeedIt() {
        #expect(media("/references/42/content", "video/mp4").streamPath == "/references/42/stream")
        #expect(!media("/references/42/content", "video/mp4").playsOnlyInParts)
        #expect(media("/references/42/content", "video/x-matroska").playsOnlyInParts)
        #expect(media("/references/42/content", "audio/mpeg").streamPath == nil)
    }

    @Test func thePlaylistOfSizesNamesEachChoice() {
        let playlist = """
        #EXTM3U
        #EXT-X-VERSION:3
        #EXT-X-STREAM-INF:BANDWIDTH=3300000,RESOLUTION=1280x720
        stream?size=720
        #EXT-X-STREAM-INF:BANDWIDTH=9000000,RESOLUTION=1920x1080
        stream?size=full
        #EXT-X-STREAM-INF:BANDWIDTH=1000000,RESOLUTION=640x360
        stream?size=360&plain=1
        """

        #expect(VideoSize.offered(in: playlist) == [.auto, .full, .lines(720), .lines(360)])
        #expect(VideoSize.offered(in: "#EXTM3U\n#EXTINF:8.000,\nstream?part=0\n").isEmpty)
    }

    @Test func aChosenSizeIsNamedInThePath() {
        #expect(VideoSize.auto.path("/references/42/stream") == "/references/42/stream")
        #expect(VideoSize.full.path("/references/42/stream") == "/references/42/stream?size=full")
        #expect(VideoSize.lines(480).path("/cast/video.m3u8?token=t") == "/cast/video.m3u8?token=t&size=480")
        #expect(VideoSize.lines(480).title == "480p")
    }

    @Test func aLinkToAFileIgnoresTheSize() {
        let file = CastLink(path: "/references/7/content", url: "/cast/video.mp4?token=t", contentType: "video/mp4")
        let parts = CastLink(path: "/references/7/content", url: "/cast/video.m3u8?token=t", contentType: "application/vnd.apple.mpegurl")

        #expect(file.url(at: .lines(480)) == "/cast/video.mp4?token=t")
        #expect(parts.url(at: .lines(480)) == "/cast/video.m3u8?token=t&size=480")
    }

    @Test func theServersWordsAreShownOnlyWhenItGaveSome() {
        #expect(Media.refused(422, "Phones play 8-bit H.264 only, and this picture is yuv420p10le."))
        #expect(Media.refused(502, "media: xixo link is not connected"))
        #expect(!Media.refused(502, ""))
        #expect(!Media.refused(502, "<html><body>Bad Gateway</body></html>"))
        #expect(!Media.refused(404, "Not Found"))
    }

    @Test func onlyAReferencesOwnContentHasOne() {
        #expect(media("/feeds/42/content", "video/x-matroska").streamPath == nil)
        #expect(media("/references/42/content/extra", "video/x-matroska").streamPath == nil)
        #expect(media("/references/4x/content", "video/x-matroska").streamPath == nil)
        #expect(media("https://elsewhere.example/references/42/content", "video/x-matroska").streamPath == nil)
    }
}
