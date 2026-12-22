import Foundation

public struct CastMessage: Equatable, Sendable {
    public var source: String
    public var destination: String
    public var namespace: String
    public var payload: String

    public static let largest = 64 * 1024

    public init(source: String, destination: String, namespace: String, payload: String) {
        self.source = source
        self.destination = destination
        self.namespace = namespace
        self.payload = payload
    }

    public func framed() -> Data {
        var body = Data([0x08, 0x00])
        for (field, text) in [(UInt8(2), source), (3, destination), (4, namespace)] { Self.put(text, as: field, in: &body) }
        body.append(contentsOf: [0x28, 0x00])
        Self.put(payload, as: 6, in: &body)

        var frame = Data(withUnsafeBytes(of: UInt32(body.count).bigEndian) { Array($0) })
        frame.append(body)
        return frame
    }

    public init?(body: Data) {
        let bytes = [UInt8](body)
        var at = 0
        var texts: [UInt64: String] = [:]

        func number() -> UInt64? {
            var value: UInt64 = 0
            for shift in stride(from: UInt64(0), to: 64, by: 7) {
                guard at < bytes.count else { return nil }
                let byte = bytes[at]
                at += 1
                value |= UInt64(byte & 0x7F) << shift
                if byte & 0x80 == 0 { return value }
            }
            return nil
        }

        while at < bytes.count {
            guard let tag = number() else { return nil }
            switch tag & 7 {
            case 0:
                guard number() != nil else { return nil }
            case 2:
                guard let length = number(), length <= UInt64(bytes.count - at) else { return nil }
                let end = at + Int(length)
                texts[tag >> 3] = String(decoding: bytes[at..<end], as: UTF8.self)
                at = end
            default:
                return nil
            }
        }

        guard let source = texts[2], let destination = texts[3], let namespace = texts[4] else { return nil }
        self.init(source: source, destination: destination, namespace: namespace, payload: texts[6] ?? "")
    }

    public static func length(_ header: Data) -> Int? {
        guard header.count == 4 else { return nil }
        let length = header.reduce(0) { $0 << 8 | Int($1) }
        return (1...largest).contains(length) ? length : nil
    }

    private static func put(_ text: String, as field: UInt8, in body: inout Data) {
        let bytes = Data(text.utf8)
        body.append(field << 3 | 2)
        var left = bytes.count
        while left >= 0x80 {
            body.append(UInt8(left & 0x7F) | 0x80)
            left >>= 7
        }
        body.append(UInt8(left))
        body.append(bytes)
    }
}

public struct CastSong: Equatable, Sendable {
    public var url: URL
    public var contentType: String
    public var title: String
    public var artist: String?
    public var album: String?
    public var cover: URL?
    public var video = false

    public init(url: URL, contentType: String, title: String, artist: String? = nil, album: String? = nil, cover: URL? = nil,
                video: Bool = false) {
        self.video = video
        self.url = url
        self.contentType = contentType
        self.title = title
        self.artist = artist
        self.album = album
        self.cover = cover
    }

    var item: JSON {
        var metadata: [String: JSON] = ["metadataType": video ? 1 : 3, "title": .string(title)]
        if let artist { metadata["artist"] = .string(artist) }
        if let album { metadata["albumName"] = .string(album) }
        if let cover { metadata["images"] = [["url": .string(cover.absoluteString)]] }

        var media: [String: JSON] = [
            "contentId": .string(url.absoluteString),
            "contentUrl": .string(url.absoluteString),
            "contentType": .string(contentType),
            "streamType": "BUFFERED",
            "metadata": .object(metadata),
        ]
        if contentType == "application/vnd.apple.mpegurl" {
            media["hlsSegmentFormat"] = "ts"
            media["hlsVideoSegmentFormat"] = "mpeg2_ts"
        }

        return ["autoplay": true, "preloadTime": 20, "media": .object(media)]
    }
}

public enum CastRepeat: String, Sendable {
    case off = "REPEAT_OFF"
    case all = "REPEAT_ALL"
    case one = "REPEAT_SINGLE"
}

public struct CastStatus: Equatable, Sendable {
    public enum State: String, Sendable {
        case idle = "IDLE", playing = "PLAYING", paused = "PAUSED", buffering = "BUFFERING", loading = "LOADING"
    }

    public var state: State
    public var idleReason: String?
    public var time: Double
    public var duration: Double?
    public var url: String?
}

public enum CastEvent: Equatable, Sendable {
    case ready(session: String)
    case volume(Double)
    case status(CastStatus)
    case refused(String)
    case closed
}

public enum JSON: Codable, Equatable, Sendable, ExpressibleByStringLiteral, ExpressibleByIntegerLiteral,
    ExpressibleByFloatLiteral, ExpressibleByBooleanLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {
    case string(String)
    case number(Double)
    case flag(Bool)
    case array([JSON])
    case object([String: JSON])
    case null

    public init(stringLiteral value: String) { self = .string(value) }
    public init(integerLiteral value: Int) { self = .number(Double(value)) }
    public init(floatLiteral value: Double) { self = .number(value) }
    public init(booleanLiteral value: Bool) { self = .flag(value) }
    public init(arrayLiteral elements: JSON...) { self = .array(elements) }
    public init(dictionaryLiteral elements: (String, JSON)...) { self = .object(Dictionary(elements) { $1 }) }

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() { self = .null }
        else if let flag = try? value.decode(Bool.self) { self = .flag(flag) }
        else if let number = try? value.decode(Double.self) { self = .number(number) }
        else if let text = try? value.decode(String.self) { self = .string(text) }
        else if let list = try? value.decode([JSON].self) { self = .array(list) }
        else { self = .object(try value.decode([String: JSON].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .string(let text): try value.encode(text)
        case .number(let number):
            if let whole = Int(exactly: number) { try value.encode(whole) } else { try value.encode(number) }
        case .flag(let flag): try value.encode(flag)
        case .array(let list): try value.encode(list)
        case .object(let held): try value.encode(held)
        case .null: try value.encodeNil()
        }
    }

    public subscript(key: String) -> JSON? { if case .object(let held) = self { held[key] } else { nil } }
    public var text: String? { if case .string(let text) = self { text } else { nil } }
    public var number: Double? { if case .number(let number) = self { number } else { nil } }
    public var list: [JSON] { if case .array(let list) = self { list } else { [] } }
}
