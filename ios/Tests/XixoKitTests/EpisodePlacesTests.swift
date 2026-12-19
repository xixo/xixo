import Testing
@testable import XixoKit

@Suite struct EpisodePlacesTests {
    @Test func aRowThatIsStillOldGivesWayToThisPhone() {
        var places = EpisodePlaces()
        places.keep("1", at: 600, finished: false, told: 0, done: false)

        #expect(places.start("1", told: 0, done: false) == 600)
        places.keep("1", at: 900, finished: false, told: 0, done: false)
        #expect(places.start("1", told: 600, done: false) == 900)
        #expect(places.start("2", told: 30, done: false) == 30)
    }

    @Test func aPlaceFromAnotherDeviceWins() {
        var places = EpisodePlaces()
        places.keep("1", at: 600, finished: false, told: 0, done: false)

        #expect(places.start("1", told: 3000, done: false) == 3000)
        #expect(places.start("1", told: 0, done: true) == 0)
    }

    @Test func aSpeakerStoppedPartwayHasNotFinished() {
        #expect(SonosSession.ended(at: 1800, of: 3600) == SonosSession.stopped)
        #expect(SonosSession.ended(at: 3595, of: 3600) == "FINISHED")
    }
}
