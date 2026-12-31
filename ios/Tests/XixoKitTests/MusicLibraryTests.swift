import Foundation
import Testing
@testable import XixoKit

@Suite struct MusicLibraryTests {
    private let albums = [
        Album(key: "1", title: "Zebra", artist: "The Beatles", year: 1969),
        Album(key: "2", title: "Älgar", artist: "beatles", year: 1965),
        Album(key: "3", title: "10,000 Days", artist: "Tool", year: 2006),
        Album(key: "4", title: "Homogenic", artist: "Björk", year: 1997),
        Album(key: "5", title: "Debut", artist: "bjork", year: 1993),
        Album(key: "singles", title: "Singles"),
    ]

    private func keys(_ order: AlbumOrder) -> [String] { MusicLibrary.sorted(albums, by: order).map(\.key) }

    @Test func albumsSortByArtistThenYearWithNoArtistLast() {
        #expect(keys(.artist) == ["2", "1", "5", "4", "3", "singles"])
    }

    @Test func albumsSortByTitleWithNumbersLast() {
        #expect(keys(.title) == ["2", "5", "4", "singles", "1", "3"])
    }

    @Test func albumsSortByYearWithNoYearLast() {
        #expect(keys(.newest) == ["3", "4", "5", "1", "2", "singles"])
        #expect(keys(.oldest) == ["2", "1", "5", "4", "3", "singles"])
    }

    @Test func shelvesFollowTheOrder() {
        #expect(MusicLibrary.shelves(albums, by: .artist).map(\.id) == ["B", "T", "#"])
        #expect(MusicLibrary.shelves(albums, by: .newest).map(\.id) == ["2000", "1990", "1960", "–"])
    }

    @Test func albumsPlayedOrAddedLastComeNewestFirst() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let held = [
            Album(key: "1", title: "One", playedAt: now.addingTimeInterval(-900)),
            Album(key: "2", title: "Two"),
            Album(key: "3", title: "Three", playedAt: now),
        ]

        #expect(MusicLibrary.played(held).map(\.key) == ["3", "1"])
        #expect(MusicLibrary.played(held, most: 1).map(\.key) == ["3"])
        #expect(MusicLibrary.added(held).isEmpty)
    }

    @Test func aDrawnCoverKeepsItsColorAndAnArtistHasInitials() {
        #expect(MusicLibrary.seed("kind-of-blue") == MusicLibrary.seed("kind-of-blue"))
        #expect(MusicLibrary.seed("kind-of-blue") < 360)
        #expect(MusicLibrary.initials("The Beatles") == "B")
        #expect(MusicLibrary.initials("Four Tet") == "FT")
        #expect(MusicLibrary.initials("A Silver Mt. Zion") == "SM")
    }

    @Test func oneArtistIsListedOnceHoweverTheNameIsSpelled() {
        let artists = MusicLibrary.artists(albums)

        #expect(artists.map(\.name) == ["beatles", "The Beatles", "Björk", "Tool"])
        #expect(artists[2].albums.map(\.key) == ["4", "5"])
        #expect(MusicLibrary.albums(of: "BJÖRK", in: albums).map(\.key) == ["4", "5"])
    }

    @Test func anArtistsPictureIsARealCoverBeforeAWaveform() {
        let drawn = Album(key: "new", title: "New", artist: "Low", year: 2020, cover: .init(id: "1", thumbnailUrl: "/wave.png"))
        let covered = Album(key: "old", title: "Old", artist: "Low", year: 1999, artUrl: "/albums/old/cover")

        #expect(MusicLibrary.artists([drawn, covered]).first?.art == "/albums/old/cover")
        #expect(MusicLibrary.artists([drawn]).first?.art == "/wave.png")
    }

    private func song(_ id: String, _ title: String, seconds: Double = 200, gone: Bool = false) throws -> Song {
        let body = """
        {"id":"\(id)","title":"\(title)","artist":"Björk","album":"Debut","albumKey":"k","number":1,"disc":1,"seconds":\(seconds),
         "feed":{"id":"f\(id)","thumbnailUrl":null,"references":[{"id":"r\(id)","role":"original","filename":"a.flac",
         "contentType":"audio/flac","contentUrl":"/\(id)","goneAt":\(gone ? "\"2026-01-01T00:00:00Z\"" : "null")}]}}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Song.self, from: Data(body.utf8))
    }

    @Test func twoCopiesOfASongAreListedOnce() throws {
        let songs = [try song("1", "Crying", gone: true), try song("2", "crying", seconds: 201), try song("3", "Venus"), try song("4", "Crying", seconds: 400)]

        #expect(MusicLibrary.once(songs).map(\.id) == ["2", "3", "4"])
        #expect(MusicLibrary.once(songs, keeping: "1").map(\.id) == ["1", "3", "4"])
    }

    @Test func anAlbumComesWithItsSongs() throws {
        let body = #"{"album":{"key":"k","title":"Debut","artist":"Björk","year":1993,"trackCount":1,"artUrl":"/a","cover":null,"tracks":[]}}"#
        let held = try JSONDecoder().decode(Operations.AlbumResult.self, from: Data(body.utf8)).album

        #expect(held?.album.title == "Debut")
        #expect(held?.artUrl == "/a")
        #expect(held?.tracks.isEmpty == true)
    }
}
