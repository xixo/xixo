import Foundation

public struct Artist: Identifiable, Hashable, Sendable {
    public let name: String
    public let albums: [Album]

    public init(name: String, albums: [Album] = []) {
        self.name = name
        self.albums = albums
    }

    public var id: String { MusicLibrary.folded(name) }

    public var art: String? { albums.lazy.compactMap(\.artUrl).first ?? albums.lazy.compactMap(\.art).first }

    public var said: String { albums.count == 1 ? "1 album" : "\(albums.count) albums" }
}

public enum AlbumOrder: String, CaseIterable, Sendable {
    case artist, title, newest, oldest
}

public struct Shelved<Item: Identifiable & Sendable>: Identifiable, Sendable where Item.ID: Sendable {
    public let id: String
    public let items: [Item]
}

public enum MusicLibrary {
    private static let other = "#"
    private static let undated = "–"

    public static func folded(_ name: String) -> String {
        name.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func filed(_ name: String) -> String {
        let plain = folded(name)
        return plain.hasPrefix("the ") ? String(plain.dropFirst(4)) : plain
    }

    public static func letter(_ name: String) -> String {
        guard let first = filed(name).first, first.isASCII, first.isLetter else { return other }
        return first.uppercased()
    }

    public static func sorted(_ albums: [Album], by order: AlbumOrder) -> [Album] {
        switch order {
        case .artist: albums.sorted { before(($0.artist, $0.year, $0.title), ($1.artist, $1.year, $1.title)) }
        case .title: albums.sorted { before($0.title, $1.title) ?? ($0.key < $1.key) }
        case .newest: dated(albums) { $0 > $1 }
        case .oldest: dated(albums) { $0 < $1 }
        }
    }

    public static func shelves(_ albums: [Album], by order: AlbumOrder) -> [Shelved<Album>] {
        shelves(sorted(albums, by: order)) { album in
            switch order {
            case .artist: album.artist.map(letter) ?? other
            case .title: letter(album.title)
            case .newest, .oldest: album.year.map { "\($0 / 10 * 10)" } ?? undated
            }
        }
    }

    public static func shelves(_ artists: [Artist]) -> [Shelved<Artist>] {
        shelves(artists) { letter($0.name) }
    }

    public static func artists(_ albums: [Album]) -> [Artist] {
        var names: [String: String] = [:]
        var held: [String: [Album]] = [:]
        for album in albums {
            guard let name = album.artist, !folded(name).isEmpty else { continue }
            names[folded(name), default: name] = names[folded(name)] ?? name
            held[folded(name), default: []].append(album)
        }
        return held.map { Artist(name: names[$0.key] ?? $0.key, albums: sorted($0.value, by: .newest)) }
            .sorted { before($0.name, $1.name) ?? ($0.id < $1.id) }
    }

    public static func played(_ albums: [Album], most: Int = 12) -> [Album] {
        Array(albums.filter { $0.playedAt != nil }.sorted { ($0.playedAt ?? .distantPast) > ($1.playedAt ?? .distantPast) }.prefix(most))
    }

    public static func added(_ albums: [Album], most: Int = 12) -> [Album] {
        Array(albums.filter { $0.addedAt != nil }.sorted { ($0.addedAt ?? .distantPast) > ($1.addedAt ?? .distantPast) }.prefix(most))
    }

    public static func seed(_ text: String) -> Int {
        Int(text.unicodeScalars.reduce(UInt32(5381)) { ($0 &* 33) &+ $1.value } % 360)
    }

    public static func initials(_ name: String) -> String {
        let words = name.split(separator: " ").filter { $0.first?.isLetter == true || $0.first?.isNumber == true }
        let kept = words.count > 1 && ["the", "a", "an"].contains(words[0].lowercased()) ? Array(words.dropFirst()) : words
        return kept.prefix(2).compactMap(\.first).map { String($0).uppercased() }.joined()
    }

    public static func albums(of name: String, in albums: [Album]) -> [Album] {
        sorted(albums.filter { $0.artist.map(folded) == folded(name) }, by: .newest)
    }

    public static func songs(of name: String, in songs: [Song]) -> [Song] {
        songs.filter { $0.artist.map(folded) == folded(name) }
    }

    public static func once(_ songs: [Song], keeping wanted: String? = nil) -> [Song] {
        var kept: [Song] = []
        var places: [String: Int] = [:]
        for song in songs {
            guard let album = song.albumKey else {
                kept.append(song)
                continue
            }
            let name = [album, "\(song.disc ?? 1)", song.number.map(String.init) ?? "", folded(song.title), folded(song.artist ?? "")]
                .joined(separator: "\u{1F}")
            guard let place = places[name], alike(kept[place], song) else {
                places[name] = kept.count
                kept.append(song)
                continue
            }
            if kept[place].id != wanted, song.id == wanted || playable(song) && !playable(kept[place]) { kept[place] = song }
        }
        return kept
    }

    private static func playable(_ song: Song) -> Bool { song.media.map { !$0.gone } ?? false }

    private static func alike(_ one: Song, _ other: Song) -> Bool {
        guard let a = one.seconds, let b = other.seconds else { return true }
        return abs(a - b) <= 3
    }

    private static func shelves<Item>(_ items: [Item], _ label: (Item) -> String) -> [Shelved<Item>] {
        var order: [String] = []
        var held: [String: [Item]] = [:]
        for item in items {
            let name = label(item)
            if held[name] == nil { order.append(name) }
            held[name, default: []].append(item)
        }
        return order.map { Shelved(id: $0, items: held[$0] ?? []) }
    }

    private static func dated(_ albums: [Album], _ earlier: (Int, Int) -> Bool) -> [Album] {
        albums.sorted { one, other in
            switch (one.year, other.year) {
            case let (a?, b?) where a != b: earlier(a, b)
            case (_?, nil): true
            case (nil, _?): false
            default: before(one.title, other.title) ?? (one.key < other.key)
            }
        }
    }

    private static func before(_ one: (String?, Int?, String), _ other: (String?, Int?, String)) -> Bool {
        guard let a = one.0, let b = other.0 else {
            if one.0 == nil, other.0 == nil { return before(one.2, other.2) ?? false }
            return one.0 != nil
        }
        if let first = before(a, b) { return first }
        if one.1 != other.1 { return (one.1 ?? .max) < (other.1 ?? .max) }
        return before(one.2, other.2) ?? false
    }

    private static func before(_ one: String, _ another: String) -> Bool? {
        let lettered = (letter(one) != other, letter(another) != other)
        if lettered.0 != lettered.1 { return lettered.0 }
        return switch filed(one).compare(filed(another), options: .numeric) {
        case .orderedAscending: true
        case .orderedDescending: false
        case .orderedSame: nil
        }
    }
}
