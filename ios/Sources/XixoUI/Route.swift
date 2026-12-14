import Foundation

public enum Route: Equatable, Sendable {
    case ask
    case scan
    case photos
    case note
    case link
    case memo
    case recordings
    case todos
    case item(String)

    public init?(url: URL) {
        guard url.scheme == "xixo" else { return nil }

        switch url.host() {
        case "ask": self = .ask
        case "scan": self = .scan
        case "photos": self = .photos
        case "note": self = .note
        case "link": self = .link
        case "memo": self = .memo
        case "recordings": self = .recordings
        case "todos": self = .todos
        case "item":
            guard let id = url.pathComponents.dropFirst().first, id.allSatisfy(\.isNumber) else { return nil }
            self = .item(id)
        default: return nil
        }
    }

    public var url: URL {
        switch self {
        case .ask: URL(string: "xixo://ask")!
        case .scan: URL(string: "xixo://scan")!
        case .photos: URL(string: "xixo://photos")!
        case .note: URL(string: "xixo://note")!
        case .link: URL(string: "xixo://link")!
        case .memo: URL(string: "xixo://memo")!
        case .recordings: URL(string: "xixo://recordings")!
        case .todos: URL(string: "xixo://todos")!
        case .item(let id): URL(string: "xixo://item/\(id)")!
        }
    }
}

enum Screen: Hashable {
    case catalog
    case ask
}
