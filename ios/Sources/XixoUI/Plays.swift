import Foundation
import XixoKit

@MainActor
final class Plays {
    static let shared = Plays()

    static var home = URL.applicationSupportDirectory
    private static var file: URL { home.appending(path: "plays.json") }

    private var log: PlayLog
    private var sending = false

    private init() {
        let data = try? Data(contentsOf: Self.file)
        log = data.flatMap { try? JSONDecoder().decode(PlayLog.self, from: $0) } ?? PlayLog()
    }

    func keep(_ play: Operations.PlayVariables, connection: Connection) async {
        log.keep(play, for: connection.origin)
        save()
        await flush(connection)
    }

    func flush(_ connection: Connection) async {
        guard !sending else { return }
        sending = true
        defer { sending = false }

        for play in log.waiting(for: connection.origin) {
            do {
                _ = try await connection.run(Operations.recordPlay, play)
                log.sent(play)
            } catch XixoError.graphQL {
                log.sent(play)
            } catch {
                break
            }
        }
        save()
    }

    static func forget() {
        shared.log = PlayLog()
        try? FileManager.default.removeItem(at: file)
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(log) else { return }
        #if os(iOS)
        try? data.write(to: Self.file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try? data.write(to: Self.file, options: .atomic)
        #endif
    }
}
