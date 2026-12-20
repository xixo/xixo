import Foundation
import Masks
import Testing
@testable import XixoKit
@testable import XixoUI

@Suite(.enabled(if: ProcessInfo.processInfo.environment["CI"] == nil))
@MainActor
struct PlayingTests {
    private func sound(_ seconds: Double) -> Data {
        let rate = 8000
        let count = Int(Double(rate) * seconds) * 2
        func little<T: FixedWidthInteger>(_ value: T) -> Data { withUnsafeBytes(of: value.littleEndian) { Data($0) } }
        let pieces: [Data] = [
            Data("RIFF".utf8), little(UInt32(36 + count)), Data("WAVEfmt ".utf8), little(UInt32(16)), little(UInt16(1)), little(UInt16(1)),
            little(UInt32(rate)), little(UInt32(rate * 2)), little(UInt16(2)), little(UInt16(16)), Data("data".utf8), little(UInt32(count)),
            Data(count: count)
        ]
        return pieces.reduce(Data(), +)
    }

    private func told(_ id: String) -> [String: Any] {
        ["id": id, "podcastId": "1", "title": "Episode \(id)", "state": "saved", "place": 0, "finished": false,
         "playUrl": "/references/\(id).wav", "podcast": ["id": "1", "title": "Tea Time", "following": true]]
    }

    private func waited(_ limit: Double = 12, for done: () -> Bool) async -> Bool {
        let start = Date()
        while Date().timeIntervalSince(start) < limit {
            if done() { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return done()
    }

    @Test func oneEpisodeSkipsItsAdAndLeadsToTheNext() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder.appending(path: "references"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for id in ["1", "2"] { try sound(30).write(to: folder.appending(path: "references/\(id).wav")) }
        Shelf.home = folder

        let fake = Fake()
        fake.on("POST", folder.appending(path: "graphql").path) { request in
            let asked = Fake.json(request)
            let id = (asked["variables"] as? [String: Any])?["id"] as? String
            switch asked["operationName"] as? String {
            case "UpNext": return (200, ["data": ["upNext": [self.told("1"), self.told("2")]]])
            case "EpisodeDetail":
                let ads = id == "1" ? [["from": 1.0, "to": 28.0]] : []
                return (200, ["data": ["episode": ["chapters": [], "ads": ads, "silences": []]]])
            default: return (200, ["data": ["keepPlace": ["episode": ["id": "1", "place": 0, "finished": true]]]])
            }
        }
        let connection = Connection(origin: folder, session: Masks.Session(account: .example(), transport: fake, vault: Vaults.memory().masks), vaults: .memory())
        let music = Music.shared
        defer { music.stop() }

        let first = try JSONDecoder().decode(Episode.self, from: JSONSerialization.data(withJSONObject: told("1")))
        await music.play(first, of: try #require(first.podcast), connection: connection)

        #expect(await waited { music.skipped != nil })
        #expect(await waited(2) { music.time >= 28 })
        #expect(await waited { music.track?.spot?.episode == "2" })
        #expect(await waited { music.playing && music.time > 0.4 })
        #expect(music.failure == nil)
    }
}
