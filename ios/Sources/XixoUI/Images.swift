import SwiftUI
import Masks
import XixoKit

actor Images {
    static let shared = Images()

    private var held: [String: Data] = [:]
    private var loading: [String: Task<Data, Error>] = [:]

    func data(at path: String, from connection: Connection) async throws -> Data {
        if let data = held[path] { return data }
        if let task = loading[path] { return try await task.value }

        let task = Task { try await connection.data(at: path) }
        loading[path] = task
        defer { loading[path] = nil }

        let data = try await task.value
        held[path] = data

        return data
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
    let path: String?
    let connection: Connection
    let fallback: String
    var size: CGFloat = 52

    @State private var image: Image?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.quaternary)

            if let image {
                image.resizable().scaledToFill()
            } else {
                Image(systemName: fallback)
                    .font(.system(size: size * 0.4))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .task(id: path) {
            guard let path, let data = try? await Images.shared.data(at: path, from: connection) else { return }

            image = Image(data: data)
        }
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
