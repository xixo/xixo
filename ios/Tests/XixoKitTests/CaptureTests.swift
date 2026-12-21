import Foundation
import Testing
@testable import XixoKit

struct CaptureTests {
    let noon = Date(timeIntervalSince1970: 1_797_854_700)
    let utc = TimeZone(identifier: "UTC")!

    @Test func aCaptureIsNamedForItsTitleAndTheMinuteItWasTaken() {
        #expect(Capture.stem(title: "  Of course:  AI can't\nmake it / ever. ", host: "example.com", at: noon, zone: utc)
            == "Of course AI can't make it ever 2026-12-21 1205")
    }

    @Test func aPageWithNoTitleIsNamedForItsSite() {
        #expect(Capture.stem(title: " ", host: "example.com", at: noon, zone: utc) == "example.com 2026-12-21 1205")
        #expect(Capture.stem(title: nil, host: nil, at: noon, zone: utc) == "Page 2026-12-21 1205")
    }

    @Test func aLongTitleIsCut() {
        let stem = Capture.stem(title: String(repeating: "a", count: 300), host: nil, at: noon, zone: utc)
        #expect(stem.count == 80 + " 2026-12-21 1205".count)
    }
}
