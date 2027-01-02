import Foundation

public enum VideoSize: Hashable, Sendable, Identifiable {
    case auto
    case full
    case lines(Int)

    public var id: String { named ?? "auto" }

    public var named: String? {
        switch self {
        case .auto: nil
        case .full: "full"
        case .lines(let height): String(height)
        }
    }

    public var title: String {
        switch self {
        case .auto: "Auto"
        case .full: "Original"
        case .lines(let height): "\(height)p"
        }
    }

    public static func offered(in playlist: String) -> [VideoSize] {
        let heights = playlist.split(whereSeparator: \.isNewline).compactMap { line -> Int? in
            guard !line.hasPrefix("#"), let query = line.split(separator: "?", maxSplits: 1).last else { return nil }

            return query.split(separator: "&").compactMap { pair -> Int? in
                pair.hasPrefix("size=") ? Int(pair.dropFirst(5)) : nil
            }.first
        }
        guard !heights.isEmpty else { return [] }

        return [.auto, .full] + Set(heights).sorted(by: >).map(VideoSize.lines)
    }

    public func path(_ stream: String) -> String {
        guard let named else { return stream }

        return stream + (stream.contains("?") ? "&" : "?") + "size=\(named)"
    }
}

extension CastLink {
    public static let playlist = "application/vnd.apple.mpegurl"

    public func url(at size: VideoSize) -> String {
        contentType == Self.playlist ? size.path(url) : url
    }
}
