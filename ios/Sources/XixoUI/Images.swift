import CryptoKit
import SwiftUI
import Masks
import XixoKit

actor Images {
    static let shared = Images()

    private let held: NSCache<NSString, NSData> = {
        let cache = NSCache<NSString, NSData>()
        cache.totalCostLimit = 48 * 1024 * 1024
        return cache
    }()
    private var loading: [String: Task<Data, Error>] = [:]

    func data(at path: String, from connection: Connection) async throws -> Data {
        let key = connection.origin.absoluteString + path
        if let data = held.object(forKey: key as NSString) { return data as Data }
        if let task = loading[key] { return try await task.value }

        let file = Self.file(for: key)
        let task = Task {
            if let data = try? Data(contentsOf: file) { return data }

            let data = try await connection.data(at: path)
            Self.keep(data, at: file)
            return data
        }
        loading[key] = task
        defer { loading[key] = nil }

        let data = try await task.value
        held.setObject(data as NSData, forKey: key as NSString, cost: data.count)

        return data
    }

    func forget() {
        held.removeAllObjects()
        try? FileManager.default.removeItem(at: Self.folder)
    }

    private static var folder: URL {
        URL.cachesDirectory.appending(path: "images")
    }

    private static func file(for key: String) -> URL {
        folder.appending(path: SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined())
    }

    private static func keep(_ data: Data, at file: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #if os(iOS)
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try? data.write(to: file, options: .atomic)
        #endif
    }
}

extension Image {
    init?(data: Data) {
        #if canImport(UIKit)
        guard let image = UIImage(data: data) else { return nil }
        self.init(uiImage: image)
        #else
        guard let image = NSImage(data: data) else { return nil }
        self.init(nsImage: image)
        #endif
    }
}

struct Thumbnail: View {
    let row: Row
    let connection: Connection
    var size: CGFloat = 56

    @State private var image: Image?

    var body: some View {
        ZStack {
            if let image {
                image.resizable().scaledToFill()
            } else {
                Poster(title: row.shown, look: row.look, compact: true)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            if image != nil {
                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.quaternary, lineWidth: 0.5)
            }
        }
        .task(id: row.thumbnailUrl) { image = await Remote.image(row.thumbnailUrl, connection) }
    }
}

enum Remote {
    static func image(_ path: String?, _ connection: Connection) async -> Image? {
        guard let path, let data = try? await Images.shared.data(at: path, from: connection) else { return nil }
        return Image(data: data)
    }
}

struct Picture: View {
    let path: String
    let connection: Connection

    @State private var image: Image?

    var body: some View {
        Group {
            if let image {
                image.resizable().scaledToFit()
            } else {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.quaternary)
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .overlay { ProgressView() }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .task(id: path) {
            guard let data = try? await Images.shared.data(at: path, from: connection) else { return }

            image = Image(data: data)
        }
    }
}

struct Tile: View {
    let row: Row
    let connection: Connection

    @State private var image: Image?

    var body: some View {
        if let email = row.email {
            EmailTile(row: row, email: email)
        } else {
            pictured
        }
    }

    private var pictured: some View {
        let look = row.look

        return Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    image.resizable().scaledToFill().transition(.opacity)
                } else {
                    Poster(title: row.shown, look: look)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if image != nil, let badge = look.badge {
                    Image(systemName: badge)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.5), radius: 3)
                        .padding(7)
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(look.name), \(row.shown)")
            .task(id: row.thumbnailUrl) {
                let found = await Remote.image(row.thumbnailUrl, connection)
                withAnimation(.easeOut(duration: 0.2)) { image = found }
            }
    }
}
