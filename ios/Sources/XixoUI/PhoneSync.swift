#if os(iOS)
import BackgroundTasks
import Foundation
import Network
import Observation
import Photos
import UniformTypeIdentifiers
import Masks
import XixoKit

@MainActor
@Observable
public final class PhoneSync: NSObject {
    public static let shared = PhoneSync()
    public static let refreshIdentifier = "network.xixo.app.photos"
    public static let processingIdentifier = "network.xixo.app.sync"
    public static let sessionIdentifier = "network.xixo.app.uploads"
    public static let batch = 40
    static let overnightBatch = 300
    static let attempts = 3

    struct Ledger: Codable {
        var since: Date?
        var done: Set<String> = []
        var failed: [String: Int] = [:]
        var lastRunAt: Date?
        var lastTold: String?
        var later: Set<String>?
    }

    private(set) var ledger = Ledger()
    private(set) var inFlight = 0
    private(set) var waiting = 0
    private(set) var memos = 0
    private(set) var authorized = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    private(set) var running = false
    private(set) var onWiFi = true
    private(set) var online = true
    private(set) var cellular = UserDefaults.standard.bool(forKey: "syncCellular")

    var photos: Bool { ledger.since != nil }
    var busy: Bool { inFlight > 0 || waiting > 0 || memos > 0 }
    var canSend: Bool { onWiFi || (cellular && online) }
    var moving: Bool { running || (inFlight > 0 && canSend) }
    var waitingFor: String? { canSend ? nil : cellular ? "Waiting for a network" : "Waiting for Wi-Fi" }

    @ObservationIgnored var connection: Connection?
    @ObservationIgnored private var held: URLSession?
    @ObservationIgnored private var finishedBackgroundEvents: (() -> Void)?
    @ObservationIgnored private let path = NWPathMonitor()
    @ObservationIgnored private var again = false
    @ObservationIgnored private var observing = false

    private var session: URLSession {
        if let held { return held }
        let configuration = URLSessionConfiguration.background(withIdentifier: Self.sessionIdentifier)
        configuration.isDiscretionary = false
        configuration.sessionSendsLaunchEvents = true
        configuration.allowsCellularAccess = true
        let made = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        held = made
        return made
    }

    override private init() {
        super.init()
        ledger = Self.load()
        if ledger.lastTold?.contains("Domain") == true { ledger.lastTold = nil }
        memos = Self.outboxed().count
        observe()
        watchNetwork()
    }

    private func watchNetwork() {
        path.pathUpdateHandler = { [weak self] update in
            let online = update.status == .satisfied
            let wifi = online && !update.usesInterfaceType(.cellular)
            Task { @MainActor in self?.reached(wifi: wifi, online: online) }
        }
        path.start(queue: .global(qos: .utility))
    }

    private func reached(wifi: Bool, online: Bool) {
        let could = canSend
        onWiFi = wifi
        self.online = online
        if canSend, !could, waiting > 0 || memos > 0 { Task { await sync() } }
    }

    func useCellular(_ on: Bool) {
        guard on != cellular else { return }
        cellular = on
        UserDefaults.standard.set(on, forKey: "syncCellular")
        held?.getAllTasks { tasks in tasks.forEach { $0.cancel() } }
        Task { await sync() }
    }

    func turnOnPhotos() async -> Bool {
        authorized = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard authorized == .authorized || authorized == .limited else { return false }

        ledger.since = .distantPast
        ledger.lastTold = nil
        save()
        observe()
        schedule()
        return true
    }

    func retry() {
        ledger.failed = [:]
        ledger.later = nil
        ledger.lastTold = nil
        save()
    }

    func turnOffPhotos() {
        ledger.since = nil
        waiting = 0
        save()
    }

    func forget() {
        ledger = Ledger()
        waiting = 0
        save()
        held?.getAllTasks { tasks in tasks.forEach { $0.cancel() } }
        try? FileManager.default.removeItem(at: Self.outbox)
        try? FileManager.default.removeItem(at: Self.bodies)
        memos = 0
        connection = nil
    }

    func keep(memo file: URL, named name: String) {
        try? FileManager.default.createDirectory(at: Self.outbox, withIntermediateDirectories: true)
        let kept = Self.outbox.appending(path: name)
        try? FileManager.default.moveItem(at: file, to: kept)
        memos = Self.outboxed().count
        Task { await sync() }
    }

    public func schedule() {
        let refresh = BGAppRefreshTaskRequest(identifier: Self.refreshIdentifier)
        refresh.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(refresh)

        guard photos else { return }
        let overnight = BGProcessingTaskRequest(identifier: Self.processingIdentifier)
        overnight.requiresNetworkConnectivity = true
        overnight.requiresExternalPower = true
        try? BGTaskScheduler.shared.submit(overnight)
    }

    public static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: processingIdentifier, using: .main) { task in
            let work = Task { @MainActor in
                await PhoneSync.shared.sync(batch: overnightBatch)
                task.setTaskCompleted(success: true)
            }
            task.expirationHandler = { work.cancel() }
        }
    }

    public func handleBackgroundEvents(completion: @escaping () -> Void) {
        finishedBackgroundEvents = completion
        _ = session
    }

    public func sync(batch: Int = batch) async {
        guard !running else { again = true; return }
        running = true
        defer {
            running = false
            if again { again = false; Task { await sync(batch: batch) } }
        }

        guard let connection = connection ?? Connection.restore(transport: URLSessionTransport(), vaults: .keychain) else { return }
        self.connection = connection

        let flying = await Set(session.allTasks.compactMap { Sent(description: $0.taskDescription) })
        inFlight = flying.count

        let outboxed = Self.outboxed().filter { !flying.contains(Sent.memo($0.lastPathComponent)) }
        memos = Self.outboxed().count

        var fresh: [String] = []
        if photos, authorized == .authorized || authorized == .limited {
            let skipping = ledger.done.union(ledger.failed.filter { $0.value >= Self.attempts }.keys)
            let later = ledger.later ?? []
            let found = Self.assets(since: ledger.since ?? .distantPast).filter { !skipping.contains($0) && !flying.contains(Sent.photo($0)) }
            fresh = found.filter { !later.contains($0) } + found.filter { later.contains($0) }
        }
        waiting = fresh.count

        let room = max(batch - inFlight, 0)
        guard room > 0, !outboxed.isEmpty || !fresh.isEmpty else { return }

        let token: String
        do {
            token = try await connection.session.accessToken()
        } catch {
            ledger.lastTold = "Open xixo to sign in again, then syncing continues."
            save()
            return
        }

        let destination = Destination.current(for: connection.origin)?.id
        var sent = 0

        for memo in outboxed where sent < room {
            guard !Task.isCancelled else { break }
            let name = memo.lastPathComponent
            if enqueue(memo, named: name, type: UTType(filenameExtension: memo.pathExtension)?.preferredMIMEType ?? "audio/mp4",
                       path: Phone.path(.memos, name), into: destination, as: .memo(name), connection: connection, token: token) {
                sent += 1
            }
        }

        var misses: [String] = []
        for identifier in fresh where sent < room && canSend {
            guard !Task.isCancelled else { break }
            switch await enqueue(photo: identifier, into: destination, connection: connection, token: token) {
            case .sent:
                sent += 1
                misses = []
            case .gone:
                misses = []
            case .missed:
                misses.append(identifier)
            }
            if misses.count >= Self.attempts {
                misses.forEach(unstrike)
                ledger.later = (ledger.later ?? []).union(misses)
                ledger.lastTold = "The phone could not read its photos just now. Syncing tries again later."
                break
            }
        }

        ledger.lastRunAt = .now
        save()
        schedule()
    }

    struct Exported: Sendable {
        let filename: String
        let type: String
        let taken: Date
    }

    nonisolated static func export(_ identifier: String, to file: URL) async throws -> Exported? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil).firstObject else { return nil }
        let resources = PHAssetResource.assetResources(for: asset)
        let wanted: [PHAssetResourceType] = asset.mediaType == .video ? [.fullSizeVideo, .video] : [.fullSizePhoto, .photo]
        guard let resource = wanted.lazy.compactMap({ kind in resources.first { $0.type == kind } }).first ?? resources.first else { return nil }

        let options = PHAssetResourceRequestOptions()
        options.isNetworkAccessAllowed = true
        try await PHAssetResourceManager.default().writeData(for: resource, toFile: file, options: options)

        return Exported(filename: resource.originalFilename,
                        type: UTType(resource.uniformTypeIdentifier)?.preferredMIMEType ?? "application/octet-stream",
                        taken: asset.creationDate ?? .now)
    }

    enum Outcome {
        case sent, gone, missed
    }

    private func unstrike(_ identifier: String) {
        guard let strikes = ledger.failed[identifier] else { return }
        ledger.failed[identifier] = strikes > 1 ? strikes - 1 : nil
    }

    private func enqueue(photo identifier: String, into destination: String?, connection: Connection, token: String) async -> Outcome {
        try? FileManager.default.createDirectory(at: Self.bodies, withIntermediateDirectories: true)
        let original = Self.bodies.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: original) }

        do {
            guard let exported = try await Self.export(identifier, to: original) else {
                ledger.failed[identifier, default: 0] = Self.attempts
                return .gone
            }
            let queued = enqueue(original, named: exported.filename, type: exported.type, path: Phone.path(.photos, exported.filename, at: exported.taken),
                                 into: destination, as: .photo(identifier), connection: connection, token: token)
            return queued ? .sent : .missed
        } catch {
            ledger.failed[identifier, default: 0] += 1
            return .missed
        }
    }

    private func enqueue(_ source: URL, named name: String, type: String, path: String, into destination: String?,
                         as sent: Sent, connection: Connection, token: String) -> Bool {
        try? FileManager.default.createDirectory(at: Self.bodies, withIntermediateDirectories: true)
        let body = Self.bodies.appending(path: UUID().uuidString + ".multipart")

        var fields = [Part(name: "path", value: path)]
        if let destination { fields.append(Part(name: "resource", value: destination)) }
        let form = Multipart(parts: fields)

        do {
            try form.write(file: "file", filename: name, contentType: type, from: source, to: body)
        } catch {
            try? FileManager.default.removeItem(at: body)
            ledger.lastTold = "The phone could not prepare an upload. It may be low on storage."
            return false
        }

        var request = URLRequest(url: connection.origin.appending(path: "uploads"))
        request.httpMethod = "POST"
        request.setValue(form.contentType, forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.allowsCellularAccess = cellular

        let task = session.uploadTask(with: request, fromFile: body)
        task.taskDescription = sent.description(body: body.lastPathComponent)
        task.resume()
        inFlight += 1
        return true
    }

    private func settle(_ description: String?, status: Int?, cancelled: Bool) {
        inFlight = max(inFlight - 1, 0)
        guard let sent = Sent(description: description) else { return }
        if let body = Sent.body(of: description) { try? FileManager.default.removeItem(at: Self.bodies.appending(path: body)) }

        switch cancelled ? nil : (status, sent) {
        case nil:
            break
        case (200, .photo(let identifier))?, (202, .photo(let identifier))?:
            ledger.done.insert(identifier)
            ledger.failed[identifier] = nil
            ledger.later?.remove(identifier)
            ledger.lastTold = nil
            waiting = max(waiting - 1, 0)
        case (200, .memo(let name))?, (202, .memo(let name))?:
            try? FileManager.default.removeItem(at: Self.outbox.appending(path: name))
            memos = Self.outboxed().count
            ledger.lastTold = nil
        case (401, _)?:
            ledger.lastTold = "xixo refused the sign-in. Open xixo to sign in again."
        case (_, .photo(let identifier))?:
            ledger.failed[identifier, default: 0] += 1
            ledger.lastTold = status.map { "xixo answered \($0) to a photo." } ?? "An upload did not reach xixo."
        case (_, .memo)?:
            ledger.lastTold = status.map { "xixo answered \($0) to a voice memo." } ?? "An upload did not reach xixo."
        }

        save()

        if inFlight == 0 {
            let stale = ledger.lastRunAt.map { $0.timeIntervalSinceNow < -120 } ?? true
            if status != 401 || stale, waiting > 0 || memos > 0 { Task { await sync() } }
            if let finishedBackgroundEvents {
                self.finishedBackgroundEvents = nil
                finishedBackgroundEvents()
            }
        }
    }

    private func observe() {
        guard photos, !observing, authorized == .authorized || authorized == .limited else { return }
        observing = true
        PHPhotoLibrary.shared().register(self)
    }

    nonisolated static func assets(since: Date) -> [String] {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "creationDate > %@ AND (mediaType == %d OR mediaType == %d)",
                                        since as NSDate, PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let fetched = PHAsset.fetchAssets(with: options)
        var identifiers: [String] = []
        identifiers.reserveCapacity(fetched.count)
        fetched.enumerateObjects { asset, _, _ in identifiers.append(asset.localIdentifier) }
        return identifiers
    }

    static var outbox: URL { URL.applicationSupportDirectory.appending(path: "Outbox", directoryHint: .isDirectory) }
    static var bodies: URL { URL.cachesDirectory.appending(path: "Uploads", directoryHint: .isDirectory) }

    static func outboxed() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: outbox, includingPropertiesForKeys: nil)) ?? []).sorted { $0.path < $1.path }
    }

    private static var file: URL {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        return URL.applicationSupportDirectory.appending(path: "photos.json")
    }

    private static func load() -> Ledger {
        guard let data = try? Data(contentsOf: file), let ledger = try? JSONDecoder().decode(Ledger.self, from: data) else { return Ledger() }
        return ledger
    }

    private func save() {
        if let data = try? JSONEncoder().encode(ledger) {
            try? data.write(to: Self.file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
}

enum Sent: Hashable {
    case photo(String)
    case memo(String)

    init?(description: String?) {
        guard let description, let split = description.firstIndex(of: ":") else { return nil }
        let kind = description[..<split]
        let rest = description[description.index(after: split)...]
        let key = rest.split(separator: "|", maxSplits: 1).first.map(String.init) ?? String(rest)
        switch kind {
        case "photo": self = .photo(key)
        case "memo": self = .memo(key)
        default: return nil
        }
    }

    func description(body: String) -> String {
        switch self {
        case .photo(let identifier): "photo:\(identifier)|\(body)"
        case .memo(let name): "memo:\(name)|\(body)"
        }
    }

    static func body(of description: String?) -> String? {
        description?.split(separator: "|", maxSplits: 1).dropFirst().first.map(String.init)
    }
}

extension PhoneSync: PHPhotoLibraryChangeObserver {
    nonisolated public func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            await self.sync()
        }
    }
}

extension PhoneSync: URLSessionTaskDelegate, URLSessionDataDelegate {
    nonisolated public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let description = task.taskDescription
        let status = error == nil ? (task.response as? HTTPURLResponse)?.statusCode : nil
        let cancelled = (error as? URLError)?.code == .cancelled
        Task { @MainActor in self.settle(description, status: status, cancelled: cancelled) }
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
