import Foundation
import Testing
@testable import XixoKit

@Suite struct PlaysTests {
    @Test func aSongCountsOnceHalfOfItIsHeard() {
        var hearing = Hearing(trackId: "7")
        for second in stride(from: 0.5, through: 100, by: 0.5) { hearing.moved(to: second) }
        #expect(hearing.seconds == 100)
        #expect(hearing.counts(length: 200))
        #expect(!hearing.counts(length: 300))
        #expect(hearing.counts(length: .nan) == false)
    }

    @Test func aJumpIsNotHeard() {
        var hearing = Hearing(trackId: "7")
        hearing.moved(to: 1)
        hearing.moved(to: 190)
        hearing.moved(to: 191)
        #expect(hearing.seconds == 2)
        #expect(!hearing.counts(length: 200))
    }

    @Test func fourMinutesCountForALongEpisode() {
        var hearing = Hearing(episodeId: "3")
        for second in stride(from: 1.0, through: 240, by: 1) { hearing.moved(to: second) }
        let play = hearing.play(length: 3600, finished: false)
        #expect(hearing.counts(length: 3600))
        #expect(play.episodeId == "3")
        #expect(play.trackId == nil)
    }

    @Test func theLogKeepsEachPlayOnceForItsServer() throws {
        let home = try #require(URL(string: "https://one.example"))
        let away = try #require(URL(string: "https://two.example"))
        let play = Hearing(trackId: "7").play(length: 200, finished: true)
        var log = PlayLog()
        log.keep(play, for: home)
        log.keep(play, for: home)
        #expect(log.waiting(for: home) == [play])
        #expect(log.waiting(for: away).isEmpty)
        log.sent(play)
        #expect(log.waiting(for: home).isEmpty)
    }
}
