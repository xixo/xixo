import Foundation
import Testing
@testable import XixoKit

@Suite struct HackerNewsTests {
    @Test func commentTextKeepsLinksAndItalicsAndEscapesTheRest() {
        let html = #"It's *not* <i>this</i>.<p>See <a href="https:&#x2F;&#x2F;example.com&#x2F;a_(b)" rel="nofollow">example.com&#x2F;a_(b)</a> &amp; more"#

        #expect(HackerNews.markdown(html) == #"It's \*not\* *this*.\#n\#nSee [example.com/a\_(b)](https://example.com/a_(b%29) & more"#)
    }

    @Test func aStoryNamesItsSiteAndFallsBackToItsDiscussion() {
        let linked = HackerNews.Item(id: 1, title: "A", url: "https://www.example.com/post")
        let asked = HackerNews.Item(id: 2, title: "Ask HN: B")
        let odd = HackerNews.Item(id: 3, title: "C", url: "javascript:alert(1)")

        #expect(linked.site == "example.com")
        #expect(linked.link.absoluteString == "https://www.example.com/post")
        #expect(asked.site == nil)
        #expect(asked.link == HackerNews.discussion(2))
        #expect(odd.link == HackerNews.discussion(3))
        #expect(HackerNews.story(from: HackerNews.discussion(42)) == 42)
    }

    @Test func aThreadFoldsEachReplyUnderItsParentAndSkipsWhatDidNotLoad() {
        let found: [Int: HackerNews.Item] = [
            10: .init(id: 10, type: "comment", kids: [11, 12]),
            11: .init(id: 11, type: "comment", kids: [13]),
            13: .init(id: 13, type: "comment"),
            20: .init(id: 20, type: "comment"),
        ]

        let tree = HackerNews.tree([10, 20, 30], from: found)

        #expect(tree.map(\.id) == [10, 20])
        #expect(tree[0].replies.map(\.id) == [11])
        #expect(tree[0].replies[0].replies.map(\.id) == [13])
        #expect(tree[0].count == 3)
    }

    @MainActor @Test func marksRememberWhatWasOpenedKeptAndWhereTheListStopped() throws {
        let defaults = try #require(UserDefaults(suiteName: "news-\(UUID().uuidString)"))
        let marks = HackerNews.Marks(defaults: defaults)

        marks.open(7)
        marks.keep(8)
        marks.list = .ask
        marks.stop(at: 99, in: .ask)

        let again = HackerNews.Marks(defaults: defaults)
        #expect(again.opened(7) && !again.opened(8))
        #expect(again.kept(8))
        #expect(again.list == .ask)
        #expect(again.stopped(in: .ask) == 99)
        #expect(again.stopped(in: .top) == nil)
        #expect(HackerNews.Marks.added(1, to: [2, 1, 3]) == [1, 2, 3])
    }
}
