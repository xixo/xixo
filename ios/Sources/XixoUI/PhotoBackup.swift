#if os(iOS)
import BackgroundTasks
import Foundation
import Observation
import Photos
import UniformTypeIdentifiers
import Masks
import XixoKit

@MainActor
@Observable
public final class PhotoBackup: NSObject {
    public static let shared = PhotoBackup()
    public static let taskIdentifier = "network.xixo.app.photos"
    public static let sessionIdentifier = "network.xixo.app.uploads"
    static let perRun = 40

    public struct Ledger: Codable {
        var since: Date?
        var done: Set<String> = []
        var failed: [String: Int] = [:]
        var lastRunAt: Date?
        var lastTold: String?
    }

    public private(set) var ledger = Ledger()
    public private(set) var inFlight = 0
    public private(set) var pending = 0
    public private(set) var authorized = PHPhotoLibrary.authorizationStatus(for: .readWrite)

    public var enabled: Bool {
        get { ledger.since != nil }
    }

    @ObservationIgnored private var held: URLSession?
    @ObservationIgnored private var finishedBackgroundEvents: (() -> Void)?

    private var session: URLSession {
        if let held { return held }
        let configuration = URLSessionConfiguration.background(withIdentifier: Self.sessionIdentifier)
        configuration.isDiscretionary = false
        configuration.sessionSendsLaunchEvents = true
        configuration.allowsCellularAccess = false
        let made = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        held = made
        return made
    }

    override private init() {
        super.init()
        ledger = Self.load()
    }

    public func turnOn() async -> Bool {
        authorized = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard authorized == .authorized || authorized == .limited else { return false }

        ledger.since = .now
        ledger.lastTold = nil
        save()
        schedule()
        return true
    }

    public func turnOff() {
        ledger.since = nil
        save()
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.taskIdentifier)
    }

    public func schedule() {
        guard enabled else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    public func handleBackgroundEvents(completion: @escaping () -> Void) {
        finishedBackgroundEvents = completion
        _ = session
    }

    public func sync(connection: Connection) async {
        guard enabled, authorized == .authorized || authorized == .limited else { return }

        let fresh = Self.newAssets(since: ledger.since ?? .now, skipping: ledger.done.union(ledger.failed.filter { $0.value >= 3 }.keys))
        pending = fresh.count
        guard !fresh.isEmpty else { return }

        let token: String
        do {
            token = try await connection.session.accessToken()
        } catch {
            ledger.lastTold = error.localizedDescription
            save()
            return
        }

        for asset in fresh.prefix(Self.perRun) {
            await enqueue(asset, connection: connection, token: token)
        }

        ledger.lastRunAt = .now
        save()
        schedule()
    }

    struct Exported: Sendable {
        let filename: String
        let type: String
    }

    nonisolated static func export(_ identifier: String, to file: URL) async throws -> Exported? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else { return nil }
        let resources = PHAssetResource.assetResources(for: asset)
        guard let resource = resources.first(where: { $0.type == .photo || $0.type == .video }) ?? resources.first else { return nil }

        try await PHAssetResourceManager.default().writeData(for: resource, toFile: file, options: nil)

        return Exported(filename: resource.originalFilename,
                        type: UTType(resource.uniformTypeIdentifier)?.preferredMIMEType ?? "application/octet-stream")
    }

    private func enqueue(_ asset: PHAsset, connection: Connection, token: String) async {
        let identifier = asset.localIdentifier
        let taken = asset.creationDate ?? .now
        let folder = FileManager.default.temporaryDirectory.appending(path: "backup", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let original = folder.appending(path: UUID().uuidString)
        let body = folder.appending(path: UUID().uuidString + ".multipart")

        do {
            guard let exported = try await Self.export(identifier, to: original) else { return }
            let data = try Data(contentsOf: original, options: .mappedIfSafe)
            let path = Phone.path(.photos, exported.filename, at: taken)
            let form = Multipart(parts: [
                Part(name: "file", filename: exported.filename, contentType: exported.type, data: data),
                Part(name: "path", value: path),
            ])
            try form.body.write(to: body, options: .atomic)
            try? FileManager.default.removeItem(at: original)

            var request = URLRequest(url: connection.origin.appending(path: "uploads"))
            request.httpMethod = "POST"
            request.setValue(form.contentType, forHTTPHeaderField: "Content-Type")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

            let task = session.uploadTask(with: request, fromFile: body)
            task.taskDescription = identifier
            task.resume()
            inFlight += 1
        } catch {
            ledger.failed[identifier, default: 0] += 1
            ledger.lastTold = error.localizedDescription
            try? FileManager.default.removeItem(at: original)
            try? FileManager.default.removeItem(at: body)
        }
    }

    private func settle(_ identifier: String, status: Int?) {
        inFlight = max(inFlight - 1, 0)

        switch status {
        case 200, 202:
            ledger.done.insert(identifier)
            ledger.failed[identifier] = nil
            pending = max(pending - 1, 0)
        case 401:
            ledger.lastTold = "xixo refused the sign-in. Open the app to sign in again."
        default:
            ledger.failed[identifier, default: 0] += 1
            ledger.lastTold = status.map { "xixo answered \($0)." } ?? "The upload did not reach xixo."
        }

        save()

        if inFlight == 0, let finishedBackgroundEvents {
            self.finishedBackgroundEvents = nil
            finishedBackgroundEvents()
        }
    }

    nonisolated static func newAssets(since: Date, skipping: Set<String>) -> [PHAsset] {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "creationDate > %@", since as NSDate)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        let fetched = PHAsset.fetchAssets(with: options)
        var assets: [PHAsset] = []
        fetched.enumerateObjects { asset, _, _ in
            if !skipping.contains(asset.localIdentifier) { assets.append(asset) }
        }
        return assets
    }

    private static var file: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        return support.appending(path: "photos.json")
    }

    private static func load() -> Ledger {
        guard let data = try? Data(contentsOf: file), let ledger = try? JSONDecoder().decode(Ledger.self, from: data) else {
            return Ledger()
        }
        return ledger
    }

    private func save() {
        if let data = try? JSONEncoder().encode(ledger) {
            try? data.write(to: Self.file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
}

extension PhotoBackup: URLSessionTaskDelegate, URLSessionDataDelegate {
    nonisolated public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let identifier = task.taskDescription ?? ""
        let status = error == nil ? (task.response as? HTTPURLResponse)?.statusCode : nil
        Task { @MainActor in self.settle(identifier, status: status) }
    }

    nonisolated public func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        Task { @MainActor in
            if let finished = self.finishedBackgroundEvents, self.inFlight == 0 {
                self.finishedBackgroundEvents = nil
                finished()
            }
        }
    }
}
#endif
