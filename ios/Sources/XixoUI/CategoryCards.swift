import SwiftUI
import XixoKit

enum CategoryCards {
    struct Card: Identifiable, Equatable, Codable {
        enum Opens: Equatable, Codable {
            case todos
            case music
            case videos
            case podcasts
            case browser
            case family([String])
            case kind(String)
        }

        let opens: Opens
        let name: String
        let count: Int?
        var main = false
        var featured = false

        var listed: Bool {
            guard main else { return false }
            if case .family = opens { return true }
            return !featured
        }

        var id: String {
            switch opens {
            case .todos: "todos"
            case .music: "music"
            case .videos: "videos"
            case .podcasts: "podcasts"
            case .browser: "browser"
            case .family(let keys): "family:\(keys.joined(separator: ","))"
            case .kind(let type): "kind:\(type)"
            }
        }

        var symbol: String {
            switch opens {
            case .todos: return "checklist"
            case .music: return "music.note"
            case .videos: return "film"
            case .podcasts: return "mic"
            case .browser: return "safari"
            case .kind(let type):
                switch Kind(type: type) {
                case .note: return "note.text"
                case .address: return "link"
                default: return "tag"
                }
            case .family(let keys):
                if keys.count > 1 { return "doc.text" }
                switch keys.first {
                case "image": return "photo"
                case "video": return "video"
                case "audio": return "waveform"
                case "pdf": return "doc.richtext"
                case "doc": return "doc.text"
                case "xlsx": return "tablecells"
                case "email": return "envelope"
                case "calendar": return "calendar"
                case "contact": return "person.crop.circle"
                case "pkpass": return "wallet.pass"
                case "page": return "globe"
                case "data": return "curlybraces"
                case "text": return "doc.plaintext"
                default: return "doc"
                }
            }
        }

        var filter: Filter {
            switch opens {
            case .todos: .todos
            case .music: .music
            case .videos: .videos
            case .podcasts: .podcasts
            case .browser: .browser
            case .family(let keys): .family(keys: keys, name: name)
            case .kind(let type): .kind(type: type, name: name)
            }
        }
    }

    struct Todos: Equatable {
        var open = 0
    }

    struct Kept: Codable {
        let origin: URL
        let cards: [Card]
    }

    private static let keptAs = "frontCards"

    static func kept(for origin: URL) -> [Card] {
        guard let data = UserDefaults.standard.data(forKey: keptAs),
              let kept = try? JSONDecoder().decode(Kept.self, from: data),
              kept.origin == origin else { return [] }

        return kept.cards
    }

    static func keep(_ cards: [Card], for origin: URL) {
        guard let data = try? JSONEncoder().encode(Kept(origin: origin, cards: cards)) else { return }

        UserDefaults.standard.set(data, forKey: keptAs)
    }

    static func forget() {
        UserDefaults.standard.removeObject(forKey: keptAs)
    }

    static let documents = ["pdf", "doc", "xlsx"]

    static var browser: Card? {
        #if os(iOS)
        Card(opens: .browser, name: "Browser", count: nil, main: true, featured: true)
        #else
        nil
        #endif
    }

    static func todos(_ connection: Connection) async -> Todos? {
        guard let lists = try? await connection.run(Operations.todoLists, Empty()).todoLists else { return nil }

        return Todos(open: lists.reduce(0) { $0 + $1.openCount })
    }

    static func cards(todos: Todos?, albums: Int? = nil, videos: Int? = nil, podcasts: Int? = nil, families: [Operations.SliceCount]?, kinds: [Operations.TypesResult.Count]) -> [Card] {
        let counted = Dictionary((families ?? []).map { ($0.key, $0.count) }, uniquingKeysWith: +)
        let typed = Dictionary(kinds.map { (Kind(type: $0.type), $0) }, uniquingKeysWith: { first, _ in first })

        func family(_ key: String, main: Bool = false, featured: Bool = false) -> Card? {
            counted[key].flatMap { $0 > 0 ? Card(opens: .family([key]), name: Family.named(key), count: $0, main: main, featured: featured) : nil }
        }

        func kind(_ kind: Kind, _ name: String, main: Bool = false) -> Card? {
            typed[kind].flatMap { $0.count > 0 ? Card(opens: .kind($0.type), name: name, count: $0.count, main: main) : nil }
        }

        let documentCount = documents.reduce(0) { $0 + (counted[$1] ?? 0) }
        let main: [Card?] = [
            Card(opens: .todos, name: "To do", count: todos?.open, main: true, featured: true),
            Card(opens: .music, name: "Music", count: albums, main: true, featured: true),
            videos.flatMap { $0 > 0 ? Card(opens: .videos, name: "Watch", count: $0, main: true, featured: true) : nil },
            Card(opens: .podcasts, name: "Podcasts", count: podcasts, main: true, featured: true),
            Card(opens: .family(["image"]), name: Family.named("image"), count: families.map { _ in counted["image"] ?? 0 }, main: true, featured: true),
            family("email", main: true, featured: true),
            browser,
            family("video", main: true),
            family("audio", main: true),
            documentCount > 0 ? Card(opens: .family(documents), name: "Documents", count: documentCount, main: true) : nil,
            kind(.note, "Notes", main: true),
            kind(.address, "Links", main: true),
            kind(.tag, "Tags", main: true),
        ]
        let shown = Set(["image", "email", "video", "audio"] + documents)
        let rest = (families ?? []).filter { !shown.contains($0.key) }.compactMap { family($0.key) } 

        return main.compactMap { $0 } + rest.sorted { ($0.count ?? 0) > ($1.count ?? 0) }
    }
}
