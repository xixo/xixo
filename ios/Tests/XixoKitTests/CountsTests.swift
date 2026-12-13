import Testing
@testable import XixoKit

@Suite struct CountsTests {
    @Test func smallCountsAreShownWhole() {
        #expect(Counts.short(0) == "0")
        #expect(Counts.short(42) == "42")
        #expect(Counts.short(999) == "999")
    }

    @Test func thousandsKeepOneDecimalUntilTen() {
        #expect(Counts.short(1000) == "1k")
        #expect(Counts.short(1250) == "1.3k")
        #expect(Counts.short(9949) == "9.9k")
        #expect(Counts.short(9950) == "10k")
        #expect(Counts.short(29137) == "29k")
        #expect(Counts.short(999_499) == "999k")
    }

    @Test func millionsFollowTheSameRule() {
        #expect(Counts.short(1_000_000) == "1M")
        #expect(Counts.short(2_480_000) == "2.5M")
        #expect(Counts.short(12_000_000) == "12M")
    }
}
