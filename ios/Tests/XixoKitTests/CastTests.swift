import Foundation
import Network
import Testing
@testable import XixoKit

@Suite struct CastTests {
    @Test func aMessageReadsBackTheWayItWasWritten() throws {
        let long = String(repeating: "é", count: 4000)
        let message = CastMessage(source: "sender-0", destination: "receiver-0", namespace: "urn:x-cast:test", payload: long)
        let frame = message.framed()

        #expect(CastMessage.length(frame.prefix(4)) == frame.count - 4)
        #expect(CastMessage(body: Data(frame.dropFirst(4))) == message)
    }

    @Test func brokenBytesAreRefused() {
        #expect(CastMessage(body: Data([0x12, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x7F])) == nil)
        #expect(CastMessage(body: Data([0x12, 0x05, 0x61])) == nil)
        #expect(CastMessage(body: Data()) == nil)
        #expect(CastMessage.length(Data([0x7F, 0xFF, 0xFF, 0xFF])) == nil)
        #expect(CastMessage.length(Data([0, 0, 0, 0])) == nil)
    }

    @Test func aFullBatchOfSongsFitsInOneMessage() throws {
        let link = URL(string: "https://xixo.example.com/cast?token=" + String(repeating: "a", count: 500))!
        let song = CastSong(url: link, contentType: "audio/flac", title: String(repeating: "t", count: 200), artist: "a", album: "b", cover: link)
        let items = JSON.array(Array(repeating: song.item, count: CastSession.batch))
        let size = try JSONEncoder().encode(items).count

        #expect(size < CastMessage.largest - 2000)
    }
}
