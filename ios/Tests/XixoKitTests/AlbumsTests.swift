import Foundation
import Testing
@testable import XixoKit

@Suite struct AlbumsTests {
    private func song(_ files: String) throws -> Song {
        let body = """
        {"id":"7","title":"So What","artist":"Miles Davis","album":"Kind of Blue","albumKey":"k","number":1,"disc":1,
         "seconds":562.4,"feed":{"id":"9","thumbnailUrl":"/t.jpg","references":[\(files)]}}
        """
        return try JSONDecoder().decode(Song.self, from: Data(body.utf8))
    }

    @Test func aSongPlaysItsOriginalAudioFile() throws {
        let held = try song("""
        {"id":"1","role":"thumbnail","filename":"t.jpg","contentType":"image/jpeg","contentUrl":"/references/1/content","goneAt":null},
        {"id":"2","role":"original","filename":"a.flac","contentType":"audio/flac","contentUrl":"/references/2/content","goneAt":null}
        """)

        #expect(held.media?.contentUrl == "/references/2/content")
        #expect(held.media?.thumbnailUrl == "/t.jpg")
    }

    @Test func aSongWithNoAudioFileHasNothingToPlay() throws {
        #expect(try song("").media == nil)
    }

    @Test func lengthsReadAsAClock() {
        #expect(Song.clock(562.4) == "9:22")
        #expect(Song.clock(3725) == "1:02:05")
        #expect(Song.clock(nil) == "")
    }
}
