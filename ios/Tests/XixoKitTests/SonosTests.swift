import Foundation
import Testing
@testable import XixoKit

@Suite struct SonosTests {
    private let state = """
    <ZoneGroupState><ZoneGroups>
    <ZoneGroup Coordinator="RINCON_A" ID="RINCON_A:1"><ZoneGroupMember UUID="RINCON_A" Location="http://192.0.2.10:1400/xml/device_description.xml" ZoneName="Kitchen"/>\
    <ZoneGroupMember UUID="RINCON_B" Location="http://192.0.2.11:1400/xml/device_description.xml" ZoneName="Den"><Satellite UUID="RINCON_S"/></ZoneGroupMember></ZoneGroup>
    <ZoneGroup Coordinator="RINCON_C" ID="RINCON_C:1"><ZoneGroupMember UUID="RINCON_C" Location="http://192.0.2.12:1400/xml/device_description.xml" ZoneName="Hall"/></ZoneGroup>
    </ZoneGroups></ZoneGroupState>
    """

    @Test func aGroupedSpeakerIsLedByItsCoordinator() {
        #expect(SonosPlayer.coordinator(of: "RINCON_B", in: state) == SonosPlayer(id: "RINCON_A", host: "192.0.2.10"))
        #expect(SonosPlayer.coordinator(of: "RINCON_S", in: state)?.id == "RINCON_A")
        #expect(SonosPlayer.coordinator(of: "RINCON_C", in: state)?.host == "192.0.2.12")
        #expect(SonosPlayer.coordinator(of: "RINCON_Z", in: state) == nil)
    }

    @Test func aTitleCannotBreakOutOfTheMessage() throws {
        let song = CastSong(url: URL(string: "https://xixo.example.com/cast/song.mp3?token=a&b=c")!, contentType: "audio/mpeg",
                            title: "</dc:title><x>&\"\u{0001}", artist: "Simon & Garfunkel")
        let call = SonosCall(.transport, "AddURIToQueue", [("EnqueuedURIMetaData", song.didl)])
        let sent = try #require(MarkupReader.read(call.body).first { $0.name == "EnqueuedURIMetaData" })
        let item = MarkupReader.read(sent.text)

        #expect(item.first { $0.name == "title" }?.text == "</dc:title><x>&\"")
        #expect(item.first { $0.name == "creator" }?.text == "Simon & Garfunkel")
        #expect(item.first { $0.name == "res" }?.text == song.url.absoluteString)
        #expect(item.contains { $0.name == "x" } == false)
    }

    @Test func aReplyIsReadWholeOrInChunks() throws {
        let body = "<r><TrackURI>https://a/?x=1&amp;y=2</TrackURI></r>"
        let plain = Data("HTTP/1.1 200 OK\r\nContent-Length: \(body.utf8.count)\r\n\r\n\(body)".utf8)
        let chunked = Data("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n\(String(body.utf8.count, radix: 16))\r\n\(body)\r\n0\r\n\r\n".utf8)

        #expect(try SonosReply(plain)?.values()["TrackURI"] == "https://a/?x=1&y=2")
        #expect(try SonosReply(chunked)?.values()["TrackURI"] == "https://a/?x=1&y=2")
        #expect(SonosReply(Data("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\nFFFF\r\nshort".utf8)) == nil)
    }

    @Test func aRefusalCarriesItsCode() throws {
        let reply = try #require(SonosReply(Data("HTTP/1.1 500 Internal Server Error\r\n\r\n<s:Fault><errorCode>714</errorCode></s:Fault>".utf8)))
        #expect(throws: SonosCall.Refused(code: 714)) { try reply.values() }
    }

    @Test func timesAndRoomNames() {
        #expect(SonosSession.clock(3725.9) == "1:02:05")
        #expect(SonosSession.seconds("0:03:34") == 214)
        #expect(SonosSession.seconds("NOT_IMPLEMENTED") == nil)
        #expect(CastDevice.room("RINCON_A@Living@Room")?.1 == "Living@Room")
        #expect(CastDevice.room("Kitchen") == nil)
    }
}
