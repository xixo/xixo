import Foundation
import Testing
@testable import XixoKit

struct TrackersTests {
    @Test func theRulesAreOneBlockForEachDomainOnOtherSites() throws {
        let rules = try #require(JSONSerialization.jsonObject(with: Data(Trackers.rules.utf8)) as? [[String: Any]])
        #expect(rules.count == Trackers.domains.count)

        let first = try #require(rules.first)
        let trigger = try #require(first["trigger"] as? [String: Any])
        #expect((first["action"] as? [String: String])?["type"] == "block")
        #expect(trigger["load-type"] as? [String] == ["third-party"])

        let filter = try #require(trigger["url-filter"] as? String)
        let pattern = try NSRegularExpression(pattern: filter)
        func matches(_ url: String) -> Bool { pattern.firstMatch(in: url, range: NSRange(url.startIndex..., in: url)) != nil }
        #expect(matches("https://\(Trackers.domains[0])/a.js"))
        #expect(matches("https://cdn.\(Trackers.domains[0])/a.js"))
        #expect(!matches("https://not\(Trackers.domains[0])/a.js"))
        #expect(!matches("https://example.com/?next=\(Trackers.domains[0])/"))
    }

    @Test func aHostIsBlockedWithItsSubdomains() {
        #expect(Trackers.blocks("doubleclick.net"))
        #expect(Trackers.blocks("Stats.G.DoubleClick.net"))
        #expect(!Trackers.blocks("notdoubleclick.net"))
        #expect(!Trackers.blocks("example.com"))
    }

    @Test func theCountNamesEachBlockedHostOnceAndLeavesOutThePageItself() {
        let hosts = ["www.googletagmanager.com", "example.com", "www.GoogleTagManager.com", "static.hotjar.com"]

        #expect(Trackers.counted(hosts, on: "example.com") == ["static.hotjar.com", "www.googletagmanager.com"])
        #expect(Trackers.counted(["www.hotjar.com"], on: "www.hotjar.com") == [])
        #expect(Trackers.counted([], on: nil) == [])
    }
}
