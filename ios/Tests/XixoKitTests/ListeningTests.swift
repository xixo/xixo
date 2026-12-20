import Foundation
import Testing
@testable import XixoKit

@Suite struct ListeningTests {
    private let detail = EpisodeDetail(
        chapters: [Chapter(at: 0, title: "Start"), Chapter(at: 60, title: "Fix")],
        ads: [Stretch(from: 100, to: 160)],
        silences: [Stretch(from: 10, to: 12), Stretch(from: 110, to: 115), Stretch(from: 200, to: 200.2)]
    )

    @Test func anAdIsSkippedFromItsStartAndNotFromItsMiddle() {
        let skips = Skips(detail, ads: true)
        #expect(skips.starts == [100])
        #expect(skips.jump(reaching: 99) == nil)
        #expect(skips.jump(reaching: 100.02)?.to == 160)
        #expect(skips.jump(reaching: 130) == nil)
        #expect(skips.jump(reaching: 160) == nil)
    }

    @Test func anAdPlaysOnceItIsAskedFor() throws {
        var skips = Skips(detail, ads: true)
        skips.spare(try #require(skips.jump(reaching: 100)))
        #expect(skips.jump(reaching: 100) == nil)
    }

    @Test func silenceIsSkippedOutsideAdsAndOnlyWhenItLasts() {
        #expect(Skips(detail, ads: true, silences: true).starts == [10, 100])
        #expect(Skips(detail, silences: true).starts == [10, 110])
        #expect(Skips(detail).starts.isEmpty)
    }

    @Test func adTimesAreUsedOnlyWithTheAudioTheyWereFoundIn() {
        #expect(detail.timed(for: "/references/2/content") == detail)
        let streamed = detail.timed(for: "/episodes/1/audio")
        #expect(streamed.ads.isEmpty && streamed.silences.isEmpty)
        #expect(streamed.chapters == detail.chapters)
    }

    @Test func theChapterIsTheLastOneReached() {
        #expect(detail.chapter(at: 59)?.title == "Start")
        #expect(detail.chapter(at: 59.6)?.title == "Fix")
        #expect(EpisodeDetail().chapter(at: 5) == nil)
    }

    @Test func aPlaceThatChangedWhileItWasSentIsSentAgain() {
        var places = PendingPlaces()
        let first = Operations.PlaceVariables(episodeId: "1", seconds: 10, finished: false)
        let later = Operations.PlaceVariables(episodeId: "1", seconds: 40, finished: false)
        places.keep(first)
        places.keep(later)
        places.sent(first)
        #expect(places.held["1"] == later)
        places.sent(later)
        #expect(places.held.isEmpty)
    }

    @Test func anEpisodeIsTheSameAfterItIsKeptOnTheDevice() throws {
        let body = #"{"id":"7","podcastId":"1","title":"Tea","state":"saved","place":5,"finished":false,"playUrl":"/a","gist":"Short.","podcast":{"id":"1","title":"Tea Time","following":true}}"#
        let episode = try JSONDecoder().decode(Episode.self, from: Data(body.utf8))
        #expect(try JSONDecoder().decode(Episode.self, from: JSONEncoder().encode(episode)) == episode)
        #expect(episode.podcast?.title == "Tea Time")
    }
}
