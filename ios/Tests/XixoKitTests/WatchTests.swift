import Foundation
import Testing
@testable import XixoKit

@Suite struct WatchTests {
    private func episode(_ number: Int) -> Shown.Episode {
        let said = #"{"id":"v\#(number)","season":1,"episode":\#(number),"feed":{"id":"f\#(number)"}}"#
        return try! JSONDecoder().decode(Shown.Episode.self, from: Data(said.utf8))
    }

    @Test func aShowNeverStartedBeginsWithItsFirstEpisode() {
        let episodes = [episode(1), episode(2)]

        #expect(Watch.next(of: episodes, given: [:]) == episodes[0])
        #expect(Watch.next(of: [], given: [:]) == nil)
    }

    @Test func anEpisodeLeftPartWayIsTheOneToPlay() {
        let episodes = [episode(1), episode(2), episode(3)]
        let watches = ["f1": Watch(feedId: "f1", seconds: 0, finished: true, at: Date(timeIntervalSince1970: 100)),
                       "f2": Watch(feedId: "f2", seconds: 300, length: 1200, at: Date(timeIntervalSince1970: 200))]

        #expect(Watch.next(of: episodes, given: watches) == episodes[1])
    }

    @Test func aFinishedEpisodeLeadsToTheNextOneNotYetWatched() {
        let episodes = [episode(1), episode(2), episode(3)]
        let watches = ["f1": Watch(feedId: "f1", seconds: 0, finished: true, at: Date(timeIntervalSince1970: 300)),
                       "f2": Watch(feedId: "f2", seconds: 0, finished: true, at: Date(timeIntervalSince1970: 200))]

        #expect(Watch.next(of: episodes, given: watches) == episodes[2])
    }

    @Test func aPlaceSaysHowMuchIsLeft() {
        let part = Watch(feedId: "f1", seconds: 1200, length: 4800)

        #expect(part.started)
        #expect(part.share == 0.25)
        #expect(part.left == "1 h left")
        #expect(Watch(feedId: "f1", seconds: 2, length: 4800).started == false)
        #expect(Watch(feedId: "f1", seconds: 0, length: 4800, finished: true).left == nil)
    }

    @Test func framesOfAVideoAreItsFrameReferencesInOrder() throws {
        let told = Data("""
        {"feed":{"references":[
          {"id":"3","role":"frame","contentUrl":"/references/3/content","at":3725.5},
          {"id":"1","role":"original","contentUrl":"/references/1/content","at":null},
          {"id":"2","role":"frame","contentUrl":"/references/2/content","at":62}
        ]}}
        """.utf8)

        let frames = try JSONDecoder().decode(Operations.FramesResult.self, from: told).frames

        #expect(frames.map(\.id) == ["2", "3"])
        #expect(frames.map(\.clock) == ["1:02", "1:02:05"])
    }
}
