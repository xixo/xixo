import Foundation
import Testing
@testable import XixoKit

struct TopPodcastsTests {
    @Test func aTopListLeavesOutTheCategoryWhenThereIsNone() throws {
        let sent = try JSONEncoder().encode(Operations.TopPodcastsVariables(country: "de", category: nil))
        #expect(String(decoding: sent, as: UTF8.self) == #"{"country":"de"}"#)
    }
}
