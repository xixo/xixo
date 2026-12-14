import Testing
@testable import XixoKit

@Suite struct TranscriptTests {
    @Test func stampedLinesKeepTheirMoment() {
        let lines = Transcript.lines("[00:00:00] Okay, garden plan.\n[00:01:05] Order seed.\n\n[01:02:03] Done.")

        #expect(lines.map(\.at) == [0, 65, 3723])
        #expect(lines.map(\.text) == ["Okay, garden plan.", "Order seed.", "Done."])
        #expect(lines.map(\.stamp) == ["0:00", "1:05", "1:02:03"])
    }

    @Test func anUnstampedLineFollowsTheOneBefore() {
        let lines = Transcript.lines("[00:00:04] First\nsecond thought\n[00:00:09]   ")

        #expect(lines.count == 2)
        #expect(lines[1].at == 4)
        #expect(lines[1].text == "second thought")
    }

    @Test func theCurrentLineIsTheLastOneAlreadySpoken() {
        let lines = Transcript.lines("[00:00:00] a\n[00:00:05] b\n[00:00:10] c")

        #expect(Transcript.current(in: lines, at: 0) == 0)
        #expect(Transcript.current(in: lines, at: 4.9) == 1)
        #expect(Transcript.current(in: lines, at: 7) == 1)
        #expect(Transcript.current(in: lines, at: 60) == 2)
        #expect(Transcript.current(in: [], at: 3) == nil)
    }

    @Test func lengthsReadLikeAClock() {
        #expect(Recording.length(0) == "0:00")
        #expect(Recording.length(156.4) == "2:36")
        #expect(Recording.length(3600) == "1:00:00")
    }
}
