import Foundation
import Testing
@testable import XixoKit

@Suite struct ShowsTests {
    private let answer = """
    {"shown": {"key": "off", "kind": "episode", "title": "The Office", "year": 2005, "count": 3, "found": true,
      "posterUrl": null, "feed": {"id": "9", "thumbnailUrl": "/thumb.jpg"}, "summary": "An office.",
      "genres": ["Comedy", "Drama", "Satire", "Workplace"], "runtime": 30, "directors": [],
      "cast": [{"name": "Steve Carell", "as": "Michael Scott"}],
      "episodes": [
        {"id": "1", "season": 1, "episode": 1, "title": "Pilot", "aired": "2005-03-24", "summary": null, "seconds": 1380, "feed": {"id": "a"}},
        {"id": "2", "season": 2, "episode": 3, "title": null, "aired": null, "summary": null, "seconds": null, "feed": {"id": "b"}},
        {"id": "3", "season": 2, "episode": 4, "title": "The Fire", "aired": null, "summary": null, "seconds": 1320, "feed": {"id": "c"}}
      ]}}
    """

    @Test func aShowDecodesAndGroupsItsEpisodesBySeason() throws {
        let shown = try #require(try JSONDecoder().decode(Operations.ShownResult.self, from: Data(answer.utf8)).shown)

        #expect(shown.byline == "2005 · 3 episodes")
        #expect(shown.details == "2005 · 30 min · Comedy, Drama, Satire")
        #expect(shown.poster == "/thumb.jpg")
        #expect(shown.seasons.map(\.name) == ["Season 1", "Season 2"])
        #expect(shown.seasons.last?.episodes.map(\.named) == ["Episode 3", "The Fire"])
        #expect(shown.seasons.first?.episodes.first?.said.hasSuffix("23 min") == true)
        #expect(shown.credit.contains("TVmaze"))
    }

    @Test func lengthsAndSearchesReadPlainly() {
        #expect(Shown.minutes(148) == "2 h 28 min")
        #expect(Shown.minutes(120) == "2 h")
        #expect(Shown.minutes(0) == nil)

        let movie = Shown(key: "inc", kind: "movie", title: "Inception", year: 2010)
        #expect(movie.byline == "2010")
        #expect(movie.matches("incep 2010"))
        #expect(!movie.matches("office"))
    }
}
