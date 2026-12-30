import Foundation
import Testing
@testable import XixoKit

@Suite struct PlayQueueTests {
    private func queue(_ count: Int, at place: Int? = nil) -> PlayQueue<Int> {
        var queue = PlayQueue<Int>()
        queue.load(Array(0..<count), at: place)
        return queue
    }

    @Test func anAlbumPlaysInOrderAndStopsAtTheEnd() {
        var queue = queue(3, at: 1)

        #expect(queue.current == 1)
        #expect(queue.next == 2)
        queue.move(to: 2)
        #expect(queue.next == nil)
    }

    @Test func shufflingKeepsTheSongThatIsPlayingAndEverySongOnce() {
        var queue = queue(20, at: 7)
        queue.shuffle(true)

        #expect(queue.current == 7)
        #expect(queue.index == 0)
        #expect(queue.items.sorted() == Array(0..<20))

        queue.move(to: 5)
        let now = queue.current
        queue.shuffle(false)

        #expect(queue.current == now)
        #expect(queue.items == Array(0..<20))
    }

    @Test func shuffleStaysOnForTheNextAlbumAndStartsWithTheSongChosen() {
        var queue = queue(5)
        queue.shuffle(true)
        queue.load(Array(100..<110), at: 4)

        #expect(queue.shuffled)
        #expect(queue.current == 104)
    }

    @Test func repeatingAnAlbumGoesAround() {
        var queue = queue(3, at: 2)
        queue.repeats = .all

        #expect(queue.next == 0)
        queue.move(to: 0)
        #expect(queue.previous == 2)
    }

    @Test func anEmptyQueueHasNothingToPlay() {
        var queue = queue(0)
        queue.shuffle(true)
        queue.repeats = .all

        #expect(queue.current == nil)
        #expect(queue.next == nil)
        #expect(queue.previous == nil)
    }

    @Test func aToneIsDarkEnoughForWhiteText() {
        for tone in [Tone(red: 1, green: 1, blue: 1), Tone(red: 1, green: 1, blue: 0), Tone(red: 0, green: 0, blue: 0)] {
            #expect(max(tone.red, tone.green, tone.blue) <= 0.43)
            #expect(max(tone.red, tone.green, tone.blue) >= 0.21)
        }
    }

    @Test func aSongAddedNextPlaysAfterTheOneThatIsPlaying() {
        var queue = queue(3, at: 1)
        queue.add([10, 11], next: true)

        #expect(queue.current == 1)
        #expect(queue.items == [0, 1, 10, 11, 2])
    }

    @Test func aSongAddedToTheQueuePlaysLast() {
        var queue = queue(3, at: 1)
        queue.add([10], next: false)

        #expect(queue.current == 1)
        #expect(queue.items == [0, 1, 2, 10])
    }

    @Test func aSongAlreadyInTheQueueMovesAndTheOnePlayingStays() {
        var queue = queue(4, at: 2)
        queue.add([0, 2, 3], next: true)

        #expect(queue.current == 2)
        #expect(queue.items == [1, 2, 0, 3])
    }

    @Test func addingWhileShuffledKeepsTheOrderAndSurvivesTurningShuffleOff() {
        var queue = queue(5, at: 2)
        queue.shuffle(true)
        queue.add([10], next: true)

        #expect(queue.current == 2)
        #expect(queue.items[1] == 10)
        #expect(queue.items.sorted() == [0, 1, 2, 3, 4, 10])

        queue.shuffle(false)
        #expect(queue.current == 2)
        #expect(queue.items.sorted() == [0, 1, 2, 3, 4, 10])
    }

    @Test func addingToAnEmptyQueueStartsIt() {
        var queue = PlayQueue<Int>()
        queue.add([7, 8], next: false)

        #expect(queue.current == 7)
        #expect(queue.items == [7, 8])
    }

    @Test func removingASongKeepsTheOnePlayingAndNeverRemovesIt() {
        var queue = queue(4, at: 2)
        queue.remove(at: 0)

        #expect(queue.current == 2)
        #expect(queue.items == [1, 2, 3])

        queue.remove(at: queue.index)
        #expect(queue.items == [1, 2, 3])

        queue.remove(at: 2)
        #expect(queue.items == [1, 2])
        #expect(queue.next == nil)
    }
}
