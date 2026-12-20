import Foundation
import Network
import SwiftUI
import XixoKit
#if os(iOS)
import UIKit
#endif

@MainActor
@Observable
final class Shelf {
    static let shared = Shelf()
    static let most = 5

    struct Held: Codable {
        let origin: URL
        var episode: Episode
        var detail: EpisodeDetail?
        let name: String
        let chosen: Bool
    }

    private struct Index: Codable {
        var held: [String: Held] = [:]
        var coming: [Episode] = []
        var comingFrom: URL?
        var places = PendingPlaces()
    }

    private(set) var fetching: Set<String> = []
    private(set) var failure: String?
    private(set) var keepsUpNext = UserDefaults.standard.object(forKey: "podcastKeepsUpNext") as? Bool ?? true
    private var index: Index
    private var tidying = false

    static var home = URL.applicationSupportDirectory
    private static var folder: URL { home.appending(path: "Episodes", directoryHint: .isDirectory) }
    private static var file: URL { folder.appending(path: "index.json") }

    private init() {
        let data = try? Data(contentsOf: Self.file)
        index = data.flatMap { try? JSONDecoder().decode(Index.self, from: $0) } ?? Index()
    }

    var size: Int {
        index.held.values.reduce(0) { $0 + ((try? Self.folder.appending(path: $1.name).resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    func holds(_ id: String) -> Bool { index.held[id] != nil }

    func file(_ id: String) -> URL? {
        guard let held = index.held[id] else { return nil }
        let file = Self.folder.appending(path: held.name)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    func detail(_ id: String) -> EpisodeDetail? { file(id) == nil ? nil : index.held[id]?.detail }

    func source(_ id: String) -> String? { file(id) == nil ? nil : index.held[id]?.episode.playUrl }

    func coming(from origin: URL) -> [Episode] { index.comingFrom == origin ? index.coming : [] }

    func next(after done: String, connection: Connection) async -> Episode? {
        if let fresh = try? await upNext(connection) { return fresh.first { $0.id != done } }
        return coming(from: connection.origin).first { $0.id != done && file($0.id) != nil }
    }

    @discardableResult
    func upNext(_ connection: Connection) async throws -> [Episode] {
        await flush(connection)
        let found = try await connection.run(Operations.upNext, Empty()).upNext
        index.coming = found
        index.comingFrom = connection.origin
        save()
        return found
    }

    func keep(_ place: Operations.PlaceVariables, connection: Connection) async {
        index.places.keep(place)
        if place.finished {
            index.coming.removeAll { $0.id == place.episodeId }
            if index.held[place.episodeId]?.chosen == false { remove(place.episodeId) }
        }
        save()
        await flush(connection)
    }

    private func flush(_ connection: Connection) async {
        for place in index.places.held.values {
            do {
                _ = try await connection.run(Operations.keepPlace, place)
                index.places.sent(place)
            } catch XixoError.graphQL {
                index.places.sent(place)
            } catch {
                break
            }
        }
        save()
    }

    func keepUpNext(_ on: Bool, connection: Connection) {
        keepsUpNext = on
        UserDefaults.standard.set(on, forKey: "podcastKeepsUpNext")
        Task { await tidy(connection) }
    }

    func tidy(_ connection: Connection) async {
        guard !tidying else { return }
        tidying = true
        defer { tidying = false }

        let wanted = keepsUpNext ? Array(coming(from: connection.origin).prefix(Self.most)) : []
        let playing = Music.shared.track?.spot?.episode
        for (id, held) in index.held where !held.chosen && id != playing && !wanted.contains(where: { $0.id == id }) { remove(id) }
        guard await Self.onWifi() else { return }
        for episode in wanted where file(episode.id) == nil {
            await fetch(episode, connection: connection, chosen: false)
        }
    }

    func fetch(_ episode: Episode, connection: Connection, chosen: Bool = true) async {
        guard !fetching.contains(episode.id) else { return }
        fetching.insert(episode.id)
        failure = nil
        defer { fetching.remove(episode.id) }
        #if os(iOS)
        let task = UIApplication.shared.beginBackgroundTask()
        defer { UIApplication.shared.endBackgroundTask(task) }
        #endif

        do {
            var request = URLRequest(url: connection.url(at: episode.playUrl))
            request.setValue(try await connection.authorization(for: "GET", episode.playUrl), forHTTPHeaderField: "Authorization")
            request.allowsExpensiveNetworkAccess = chosen
            request.allowsConstrainedNetworkAccess = chosen
            let (landed, response) = try await URLSession.shared.download(for: request)
            guard let answer = response as? HTTPURLResponse, answer.statusCode == 200 else {
                throw XixoError.unexpectedStatus((response as? HTTPURLResponse)?.statusCode ?? 0, "")
            }
            let detail = try? await connection.run(Operations.episodeDetail, .init(id: episode.id)).episode
            let ending = Self.endings[answer.mimeType ?? ""] ?? "mp3"
            let name = "\(episode.id).\(ending)"
            var folder = Self.folder
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? folder.setResourceValues(values)
            let file = folder.appending(path: name)
            try? FileManager.default.removeItem(at: file)
            try FileManager.default.moveItem(at: landed, to: file)
            #if os(iOS)
            try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: file.path)
            #endif
            index.held[episode.id] = Held(origin: connection.origin, episode: episode, detail: detail, name: name, chosen: chosen)
            save()
        } catch {
            if chosen { failure = error.localizedDescription }
        }
    }

    func failureSeen() { failure = nil }

    func remove(_ id: String) {
        guard let held = index.held.removeValue(forKey: id) else { return }
        try? FileManager.default.removeItem(at: Self.folder.appending(path: held.name))
        save()
    }

    static func forget() {
        shared.index = Index()
        try? FileManager.default.removeItem(at: folder)
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(index) else { return }
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        #if os(iOS)
        try? data.write(to: Self.file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try? data.write(to: Self.file, options: .atomic)
        #endif
    }

    private static let endings = ["audio/mpeg": "mp3", "audio/mp4": "m4a", "audio/x-m4a": "m4a", "audio/aac": "aac", "audio/wav": "wav", "audio/flac": "flac"]

    private static func onWifi() async -> Bool {
        let monitor = NWPathMonitor()
        defer { monitor.cancel() }
        for await path in monitor { return path.status == .satisfied && !path.isExpensive && !path.isConstrained }
        return false
    }
}
