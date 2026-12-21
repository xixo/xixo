import Foundation
import Testing
@testable import XixoKit

@Suite struct LinkingTests {
    private let linkUp = LinkUp(xixo: "https://xixo.example.com", systems: ["linux", "darwin"])

    private func resource(_ id: String, key: String, name: String, machineId: String? = nil, connected: Bool? = nil) throws -> Resource {
        var text = AdminTests.resource
            .replacingOccurrences(of: "\"id\":\"7\"", with: "\"id\":\"\(id)\"")
            .replacingOccurrences(of: "\"key\":\"photos\",\"name\":null", with: "\"key\":\"\(key)\",\"name\":\"\(name)\"")
            .replacingOccurrences(of: "\"machineId\":\"3\"", with: "\"machineId\":\(machineId.map { "\"\($0)\"" } ?? "null")")
        if let connected {
            text = text.replacingOccurrences(of: "\"machine\":null", with: """
            "machine":{"hostname":"\(key)","system":null,"model":null,"kind":"server","version":null,"release":null,"current":null,
             "updates":true,"updateState":"idle","connected":\(connected),"seenAt":null,"folders":[],"writable":[]}
            """)
        }
        return try GraphQLJSON.decoder.decode(Resource.self, from: Data(text.utf8))
    }

    @Test func messagesAndCallsAreKeptThroughTheCommand() {
        let kept = LinkUp.keep(LinkUp.keepCalls, true, in: LinkUp.keep(LinkUp.keepMessages, true, in: "~/Documents"))
        #expect(kept == "~/Documents keep:messages keep:calls")
        #expect(LinkUp.keeps(LinkUp.keepMessages, in: kept))
        #expect(LinkUp.keep(LinkUp.keepMessages, false, in: kept) == "~/Documents keep:calls")
    }

    @Test func voiceMemosAreAddedOnceAndTakenAwayAgain() {
        let kept = LinkUp.voiceMemos(true, in: LinkUp.voiceMemos(true, in: "~/Documents '/srv/a b'"))
        #expect(LinkUp.keepsVoiceMemos(kept))
        #expect(linkUp.command(sharing: kept).hasSuffix(
            "-- ~/Documents '/srv/a b' ~/'Library/Group Containers/group.com.apple.VoiceMemos.shared/Recordings'"
        ))
        #expect(LinkUp.voiceMemos(false, in: kept) == "~/Documents \"/srv/a b\"")
    }

    @Test func theCommandQuotesFoldersAndLeavesHomeToTheShell() {
        #expect(linkUp.command(sharing: " ") == "curl -fsSL https://xixo.example.com/link.sh | sh")
        #expect(linkUp.command(sharing: "~/Documents /srv/media:rw").hasSuffix("| sh -s -- ~/Documents /srv/media:rw"))
        #expect(linkUp.command(sharing: "'/data/My Photos' \u{201C}/srv/a b\u{201D}").hasSuffix("-- '/data/My Photos' '/srv/a b'"))
        #expect(linkUp.command(sharing: "~/$(reboot);ls").hasSuffix("-- ~/'$(reboot);ls'"))
        #expect(LinkUp.argument("/srv/jon's") == "'/srv/jon'\\''s'")
        #expect(linkUp.offered == ["darwin", "linux"])
    }

    @Test func resourcesSitUnderTheirMachineWithoutItsNameAndBuiltInsSitApart() throws {
        let hub = try resource("1", key: "local", name: "Hub", connected: true)
        let media = try resource("2", key: "media", name: "media", connected: true)
        let away = try resource("3", key: "attic", name: "Attic", connected: false)
        let films = try resource("4", key: "films", name: "Films on media", machineId: "2")
        let bucket = try resource("5", key: "bucket", name: "Bucket")
        let weather = try resource("6", key: "weather", name: "Weather")
        let tool = try JSONDecoder().decode(BuiltIn.self, from: Data("""
        {"key":"weather","name":"Weather","does":"","sends":"","state":"working","checkError":null,"resourceId":"6"}
        """.utf8))

        let groups = ResourceGroup.grouped([away, weather, films, media, bucket, hub], builtIn: [tool])

        #expect(groups.map(\.name) == ["xixo server", "media", "Attic"])
        #expect(groups.map { $0.rows.map(\.id) } == [["5"], ["4"], []])
        #expect(groups[1].title(of: films) == "Films")
        #expect(groups[0].title(of: bucket) == "Bucket")
    }

    @Test func withNoMachineEverythingSitsUnderTheHub() throws {
        let groups = ResourceGroup.grouped([try resource("5", key: "bucket", name: "Bucket")])

        #expect(groups.map(\.name) == ["xixo server"])
        #expect(groups[0].rows.count == 1)
    }
}
