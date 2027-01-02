#if os(iOS)
import BackgroundTasks
import Foundation
import Network
import Observation
import Photos
import UIKit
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
    static let exports = 4
    static let parallel = 6
    static let continuedPrefix = "network.xixo.app.sync.continued"
    static let stalled: Duration = .seconds(120)

    struct Ledger: Codable {
        var origin: String?
        var since: Date?
        var done: Set<String> = []
        var failed: [String: Int] = [:]
        var lastRunAt: Date?
        var lastTold: String?
        var later: Set<String>?
        var cellular: Bool?
        var categories: [String]?
        var offered: Bool?
    }

    private(set) var ledger = Ledger()
    private(set) var inFlight = 0
    private(set) var waiting = 0
    private(set) var memos = 0
    private(set) var authorized = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    private(set) var running = false
    private(set) var onWiFi = true
    private(set) var online = true

    enum Category: String, CaseIterable, Identifiable {
        case photos, videos, screenshots

        var id: String { rawValue }

        var shown: String {
            switch self {
            case .photos: "Photos"
            case .videos: "Videos"
            case .screenshots: "Screenshots"
            }
        }

        static let key = "syncCategories"

        var predicate: String {
            let screenshot = PHAssetMediaSubtype.photoScreenshot.rawValue
            return switch self {
            case .photos: "(mediaType == \(PHAssetMediaType.image.rawValue) AND (mediaSubtypes & \(screenshot)) == 0)"
            case .videos: "mediaType == \(PHAssetMediaType.video.rawValue)"
            case .screenshots: "(mediaType == \(PHAssetMediaType.image.rawValue) AND (mediaSubtypes & \(screenshot)) != 0)"
            }
        }
    }

    var photos: Bool { ledger.since != nil }
    var cellular: Bool { ledger.cellular ?? false }
    var categories: Set<Category> {
        ledger.categories.map { Set($0.compactMap(Category.init(rawValue:))) } ?? Set(Category.allCases)
    }
    var busy: Bool { inFlight > 0 || waiting > 0 || memos > 0 }
    var canSend: Bool { onWiFi || (cellular && online) }
    var moving: Bool { running || (inFlight > 0 && canSend) }
    var waitingFor: String? { canSend ? nil : cellular ? "Waiting for a network" : "Waiting for Wi-Fi" }

    @ObservationIgnored var connection: Connection?
    @ObservationIgnored private var held: URLSession?
    @ObservationIgnored private var heldDirect: URLSession?
    @ObservationIgnored private var draining = false
    @ObservationIgnored private var finishedBackgroundEvents: (() -> Void)?
    @ObservationIgnored private let path = NWPathMonitor()
    @ObservationIgnored private var again = false
    @ObservationIgnored private var ordinary = false
    @ObservationIgnored private var ended: Set<String> = []
    @ObservationIgnored private var continuing = false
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

    private var direct: URLSession {
        if let heldDirect { return heldDirect }
        let configuration = URLSessionConfiguration.default
        configuration.allowsCellularAccess = true
        configuration.timeoutIntervalForRequest = 300
        let made = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        heldDirect = made
        return made
    }

    private var awake: Bool { draining || UIApplication.shared.applicationState == .active }

    override private init() {
        super.init()
        if let origin = Connection.site(in: .keychain)?.origin { ledger = Self.load(origin.absoluteString) }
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
        ledger.cellular = on
        save()
        held?.getAllTasks { tasks in tasks.forEach { $0.cancel() } }
        heldDirect?.getAllTasks { tasks in tasks.forEach { $0.cancel() } }
        Task { await sync() }
    }

    func sync(_ category: Category, on: Bool) {
        var chosen = categories
        if on { chosen.insert(category) } else { chosen.remove(category) }
        ledger.categories = chosen.map(\.rawValue).sorted()
        save()
        Task { await sync() }
    }

    func turnOnPhotos() async -> Bool {
        authorized = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        guard authorized == .authorized || authorized == .limited else { return false }

        if let connection { open(connection.origin) }
        ledger.since = .distantPast
        ledger.offered = true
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

    func attach(_ connection: Connection) {
        self.connection = connection
        open(connection.origin)
    }

    func away() {
        save()
        waiting = 0
        connection = nil
        stopUploads()
    }

    func forget(at origin: URL?) {
        if let origin, let loaded = ledger.origin, loaded != origin.absoluteString {
            try? FileManager.default.removeItem(at: Self.file(for: origin.absoluteString))
        } else {
            forget()
        }
    }

    func forget() {
        if let origin = ledger.origin { try? FileManager.default.removeItem(at: Self.file(for: origin)) }
        ledger = Ledger()
        waiting = 0
        stopUploads()
        try? FileManager.default.removeItem(at: Self.outbox)
        try? FileManager.default.removeItem(at: Self.bodies)
        memos = 0
        connection = nil
    }

    private func stopUploads() {
        held?.getAllTasks { tasks in tasks.forEach { $0.cancel() } }
        heldDirect?.getAllTasks { tasks in tasks.forEach { $0.cancel() } }
    }

    private func open(_ origin: URL) {
        let shown = origin.absoluteString
        guard ledger.origin != shown else { return }

        if ledger.origin != nil {
            save()
            stopUploads()
        }
        waiting = 0
        ledger = Self.load(shown)
        save()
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

    func keepGoing() {
        guard #available(iOS 26, *), !continuing, canSend, waiting + memos > Self.batch else { return }

        let identifier = "\(Self.continuedPrefix).\(UUID().uuidString)"
        let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { task in
            MainActor.assumeIsolated {
                guard let task = task as? BGContinuedProcessingTask else { return task.setTaskCompleted(success: false) }
                PhoneSync.shared.drain(task)
            }
        }
        guard registered else { return }

        let request = BGContinuedProcessingTaskRequest(identifier: identifier, title: "Syncing this phone", subtitle: left)
        request.strategy = .fail
        do {
            try BGTaskScheduler.shared.submit(request)
            continuing = true
        } catch {
            continuing = false
        }
    }

    private var left: String {
        let count = waiting + memos
        return count == 1 ? "1 item left" : "\(count.formatted()) items left"
    }

    @available(iOS 26, *)
    private func drain(_ task: BGContinuedProcessingTask) {
        let total = waiting + memos + inFlight
        let doneBefore = ledger.done.count
        task.progress.totalUnitCount = Int64(max(total, 1))

        draining = true
        let work = Task { @MainActor in
            var moved = ContinuousClock.now
            var lastDone = doneBefore

            while !Task.isCancelled, canSend, waiting + memos + inFlight > 0 {
                await sync()
                if ledger.done.count != lastDone {
                    lastDone = ledger.done.count
                    moved = .now
                }
                if ContinuousClock.now - moved > Self.stalled { break }
                task.progress.completedUnitCount = Int64(min(max(lastDone - doneBefore, 0), total))
                task.updateTitle("Syncing this phone", subtitle: left)
                try? await Task.sleep(for: .seconds(3))
            }

            continuing = false
            draining = false
            task.setTaskCompleted(success: waiting + memos == 0)
        }
        task.expirationHandler = {
            work.cancel()
            Task { @MainActor in
                PhoneSync.shared.continuing = false
                PhoneSync.shared.draining = false
            }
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
        open(connection.origin)

        var queued = await session.allTasks
        if awake {
            let stuck = queued.filter { $0.state == .running && $0.countOfBytesSent == 0 && !Sent.isPart($0.taskDescription) }
            stuck.forEach { $0.cancel() }
            queued.removeAll { stuck.contains($0) }
        }
        let all = queued + (await heldDirect?.allTasks ?? [])
        let flying = Set(all.compactMap { Sent(description: $0.taskDescription) })
        inFlight = flying.count
        Self.sweep(keeping: Set(all.compactMap { Sent.body(of: $0.taskDescription) }))

        let outboxed = Self.outboxed().filter { !flying.contains(Sent.memo($0.lastPathComponent)) }
        memos = Self.outboxed().count

        var fresh: [String] = []
        if photos, authorized == .authorized || authorized == .limited {
            let skipping = ledger.done.union(ledger.failed.filter { $0.value >= Self.attempts }.keys)
            let later = ledger.later ?? []
            let found = Self.assets(since: ledger.since ?? .distantPast, of: categories).filter { !skipping.contains($0) && !flying.contains(Sent.photo($0)) }
            fresh = found.filter { !later.contains($0) } + found.filter { later.contains($0) }
        }
        waiting = fresh.count

        let room = max((awake ? Self.parallel : batch) - inFlight, 0)
        guard room > 0, !outboxed.isEmpty || !fresh.isEmpty else { return }

        let authorization: String
        do {
            authorization = try await connection.authorization(for: "POST", "/uploads")
        } catch MasksError.signedOut {
            ledger.lastTold = "Open xixo to sign in again, then syncing continues."
            save()
            return
        } catch {
            ledger.lastTold = error.syncStopped
            save()
            return
        }

        let destination = Destination.current(for: connection.origin)?.id
        var sent = 0
        ordinary = false

        for memo in outboxed where sent < room {
            guard !Task.isCancelled else { break }
            let name = memo.lastPathComponent
            if await enqueue(memo, named: name, type: UTType(filenameExtension: memo.pathExtension)?.preferredMIMEType ?? "audio/mp4",
                       path: Phone.path(.memos, name), into: destination, as: .memo(name), connection: connection, authorization: authorization) {
                sent += 1
            }
        }

        var misses: [String] = []
        var queue = fresh[...]
        exporting: while sent < room, canSend, !queue.isEmpty, !Task.isCancelled {
            let group = Array(queue.prefix(min(Self.exports, room - sent)))
            queue = queue.dropFirst(group.count)

            let prepared = await Self.prepare(group)

            for found in prepared {
                let identifier = found.identifier
                switch await enqueue(found, into: destination, connection: connection, authorization: authorization) {
                case .sent:
                    sent += 1
                    misses = []
                case .gone:
                    misses = []
                case .missed:
                    misses.append(identifier)
                }
                if misses.count >= Self.attempts {
                    prepared.forEach { try? FileManager.default.removeItem(at: $0.file) }
                    misses.forEach(unstrike)
                    ledger.later = (ledger.later ?? []).union(misses)
                    ledger.lastTold = "The phone could not read its photos just now. Syncing tries again later."
                    break exporting
                }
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

    struct Prepared: Sendable {
        let index: Int
        let identifier: String
        let file: URL
        let exported: Exported?
        let failed: Bool
    }

    nonisolated static func prepare(_ identifiers: [String]) async -> [Prepared] {
        try? FileManager.default.createDirectory(at: bodies, withIntermediateDirectories: true)

        return await withTaskGroup(of: Prepared.self, returning: [Prepared].self) { tasks in
            for (index, identifier) in identifiers.enumerated() {
                tasks.addTask {
                    let file = bodies.appending(path: UUID().uuidString)
                    do {
                        return Prepared(index: index, identifier: identifier, file: file,
                                        exported: try await export(identifier, to: file), failed: false)
                    } catch {
                        return Prepared(index: index, identifier: identifier, file: file, exported: nil, failed: true)
                    }
                }
            }
            var found: [Prepared] = []
            for await prepared in tasks { found.append(prepared) }
            return found.sorted { $0.index < $1.index }
        }
    }

    private func enqueue(_ prepared: Prepared, into destination: String?, connection: Connection, authorization: String) async -> Outcome {
        defer { try? FileManager.default.removeItem(at: prepared.file) }
        let identifier = prepared.identifier

        if prepared.failed {
            strike(identifier, why: "the photo could not be read")
            return .missed
        }
        guard let exported = prepared.exported else {
            ledger.failed[identifier, default: 0] = Self.attempts
            return .gone
        }

        let queued = await enqueue(prepared.file, named: exported.filename, type: exported.type,
                             path: Phone.path(.photos, exported.filename, at: exported.taken),
                             into: destination, as: .photo(identifier), connection: connection, authorization: authorization)
        return queued ? .sent : .missed
    }

    private func enqueue(_ source: URL, named name: String, type: String, path: String, into destination: String?,
                         as sent: Sent, connection: Connection, authorization: String) async -> Bool {
        try? FileManager.default.createDirectory(at: Self.bodies, withIntermediateDirectories: true)

        if !ordinary {
            switch await Self.opened(source, at: path, into: destination, through: connection) {
            case .success(.held):
                kept(sent)
                save()
                return true
            case .success(.direct(let ticket)):
                return put(source, with: ticket, as: sent)
            case .success(.parts(let sliced)):
                return await put(source, in: sliced, as: sent, through: connection)
            case .success(.ordinary):
                ordinary = true
            case .failure(let refusal):
                refused(sent, because: refusal)
                return false
            }
        }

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
        request.setValue(authorization, forHTTPHeaderField: "Authorization")
        request.allowsCellularAccess = cellular

        let task = (awake ? direct : session).uploadTask(with: request, fromFile: body)
        task.taskDescription = sent.description(body: body.lastPathComponent, origin: ledger.origin)
        task.resume()
        inFlight += 1
        return true
    }

    nonisolated static func opened(_ source: URL, at path: String, into destination: String?,
                                   through connection: Connection) async -> Result<Opened, Error> {
        do {
            let size = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            let digest = try Fingerprint.sha256(of: source)
            return .success(try await connection.direct(at: path, size: size, sha256: digest, into: destination))
        } catch {
            return .failure(error)
        }
    }

    nonisolated static func closed(_ ticket: String, through connection: Connection) async -> Int? {
        for attempt in 1...3 {
            do {
                _ = try await connection.arrived(ticket)
                return 202
            } catch XixoError.unexpectedStatus(let status, _) {
                return status
            } catch MasksError.signedOut {
                return 401
            } catch {
                try? await Task.sleep(for: .seconds(2 * attempt))
            }
        }
        return nil
    }

    private func put(_ source: URL, with ticket: Ticket, as sent: Sent) -> Bool {
        let body = Self.bodies.appending(path: UUID().uuidString + ".direct")

        do {
            do {
                try FileManager.default.linkItem(at: source, to: body)
            } catch {
                try FileManager.default.copyItem(at: source, to: body)
            }
        } catch {
            ledger.lastTold = "The phone could not prepare an upload. It may be low on storage."
            return false
        }

        var request = ticket.request
        request.allowsCellularAccess = cellular

        let task = (awake ? direct : session).uploadTask(with: request, fromFile: body)
        task.taskDescription = sent.description(body: body.lastPathComponent, ticket: ticket.id, origin: ledger.origin)
        task.resume()
        inFlight += 1
        return true
    }

    private func put(_ source: URL, in sliced: Sliced, as sent: Sent, through connection: Connection) async -> Bool {
        let cut: [Cut]
        do {
            cut = try await Self.cut(source, into: sliced, through: connection)
        } catch {
            await connection.abandon(sliced.id)
            ledger.lastTold = "The phone could not prepare an upload. It may be low on storage."
            return false
        }

        for (number, part) in cut.enumerated() {
            var request = part.request
            request.allowsCellularAccess = cellular

            let task = (awake ? direct : session).uploadTask(with: request, fromFile: part.body)
            task.taskDescription = sent.description(body: part.body.lastPathComponent, ticket: "\(sliced.id)\(Sent.part)\(number + 1)",
                                                    origin: ledger.origin)
            if number < Self.partsAtOnce { task.resume() }
        }

        inFlight += 1
        return true
    }

    static let partsAtOnce = 3

    struct Cut: Sendable {
        let request: URLRequest
        let body: URL
    }

    nonisolated static func cut(_ source: URL, into sliced: Sliced, through connection: Connection) async throws -> [Cut] {
        var made: [Cut] = []

        do {
            for number in 1...max(sliced.parts.count, 1) {
                let body = bodies.appending(path: UUID().uuidString + ".part")
                made.append(Cut(request: try await connection.part(number, of: sliced.id).request, body: body))
                try Sliced.write(part: number, size: sliced.parts.size, of: source, to: body)
            }
        } catch {
            made.forEach { try? FileManager.default.removeItem(at: $0.body) }
            throw error
        }

        return made
    }

    private func settle(part description: String, of upload: String, status: Int?, cancelled: Bool) async {
        if let body = Sent.body(of: description) { try? FileManager.default.removeItem(at: Self.bodies.appending(path: body)) }

        let queued = await session.allTasks + (await heldDirect?.allTasks ?? [])
        let rest = queued.filter { $0.state != .completed && Sent.upload(of: $0.taskDescription) == upload }
        let whole = Sent(description: description)?.description(body: Sent.none, ticket: upload, origin: Sent.origin(of: description))

        if !cancelled, let status, (200..<300).contains(status) {
            guard !ended.contains(upload) else { return }
            let room = Self.partsAtOnce - rest.count { $0.state == .running }
            rest.filter { $0.state == .suspended }.prefix(max(room, 0)).forEach { $0.resume() }
            guard rest.isEmpty, ended.insert(upload).inserted else { return }
            return settle(whole, status: status, cancelled: false)
        }

        guard ended.insert(upload).inserted else { return }
        rest.forEach { $0.cancel() }
        let moved = Sent.origin(of: description).map { $0 != ledger.origin } ?? false
        if !moved { await (connection ?? Connection.restore(transport: URLSessionTransport(), vaults: .keychain))?.abandon(upload) }
        settle(Sent.plain(whole), status: status, cancelled: cancelled)
    }

    private func refused(_ sent: Sent, because refusal: Error) {
        switch (refusal, sent) {
        case (MasksError.signedOut, _), (XixoError.unexpectedStatus(401, _), _):
            ledger.lastTold = "xixo refused the sign-in. Open xixo to sign in again."
        case (XixoError.unexpectedStatus(let status, _), .photo(let identifier)):
            strike(identifier, why: "xixo answered \(status)")
            ledger.lastTold = "xixo answered \(status) to a photo."
        case (XixoError.unexpectedStatus(let status, _), .memo):
            ledger.lastTold = "xixo answered \(status) to a voice memo."
        default:
            ledger.lastTold = "An upload did not reach xixo. Syncing tries it again."
        }
    }

    private func kept(_ sent: Sent) {
        switch sent {
        case .photo(let identifier):
            ledger.done.insert(identifier)
            ledger.failed[identifier] = nil
            ledger.later?.remove(identifier)
            waiting = max(waiting - 1, 0)
        case .memo(let name):
            try? FileManager.default.removeItem(at: Self.outbox.appending(path: name))
            memos = Self.outboxed().count
        }
        ledger.lastTold = nil
    }

    private func strike(_ identifier: String, why: String) {
        ledger.failed[identifier, default: 0] += 1
        guard ledger.failed[identifier] == Self.attempts else { return }
        Reports.shared.add(AppReport(errorClass: "UploadGaveUp", message: "A photo was tried \(Self.attempts) times: \(why)",
                                     screen: "/photo-sync"))
    }

    private func settle(_ description: String?, status: Int?, cancelled: Bool) {
        let cancelled = cancelled || Sent.origin(of: description).map { $0 != ledger.origin } ?? false

        if let description, let upload = Sent.upload(of: description), Sent.ticket(of: description) != upload {
            Task { await self.settle(part: description, of: upload, status: status, cancelled: cancelled) }
            return
        }

        if !cancelled, let status, (200..<300).contains(status), let ticket = Sent.ticket(of: description) {
            let connection = connection ?? Connection.restore(transport: URLSessionTransport(), vaults: .keychain)
            Task {
                let closed: Int? = if let connection { await Self.closed(ticket, through: connection) } else { nil }
                self.settle(Sent.plain(description), status: closed, cancelled: false)
            }
            return
        }

        inFlight = max(inFlight - 1, 0)
        guard let sent = Sent(description: description) else { return }
        if let body = Sent.body(of: description) { try? FileManager.default.removeItem(at: Self.bodies.appending(path: body)) }

        switch cancelled ? nil : (status, sent) {
        case nil:
            break
        case (200, _)?, (202, _)?:
            kept(sent)
        case (401, _)?:
            ledger.lastTold = "xixo refused the sign-in. Open xixo to sign in again."
        case (nil, _)?:
            ledger.lastTold = "An upload did not reach xixo. Syncing tries it again."
        case (_, .photo(let identifier))?:
            strike(identifier, why: "xixo answered \(status ?? 0)")
            ledger.lastTold = status.map { "xixo answered \($0) to a photo." }
        case (_, .memo)?:
            ledger.lastTold = status.map { "xixo answered \($0) to a voice memo." }
        }

        save()

        let stale = ledger.lastRunAt.map { $0.timeIntervalSinceNow < -120 } ?? true
        if inFlight <= Self.batch / 2, status != 401 || stale, waiting > 0 || memos > 0 { Task { await sync() } }

        if inFlight == 0 {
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

    nonisolated static func assets(since: Date, of categories: Set<Category>) -> [String] {
        guard !categories.isEmpty else { return [] }
        let options = PHFetchOptions()
        let kinds = Category.allCases.filter { categories.contains($0) }.map(\.predicate).joined(separator: " OR ")
        options.predicate = NSPredicate(format: "creationDate > %@ AND (\(kinds))", since as NSDate)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let fetched = PHAsset.fetchAssets(with: options)
        var photos: [String] = []
        var videos: [String] = []
        photos.reserveCapacity(fetched.count)
        fetched.enumerateObjects { asset, _, _ in
            if asset.mediaType == .video { videos.append(asset.localIdentifier) } else { photos.append(asset.localIdentifier) }
        }
        return photos + videos
    }

    static var outbox: URL { URL.applicationSupportDirectory.appending(path: "Outbox", directoryHint: .isDirectory) }
    nonisolated static var bodies: URL { URL.cachesDirectory.appending(path: "Uploads", directoryHint: .isDirectory) }

    nonisolated static func sweep(keeping live: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(at: bodies, includingPropertiesForKeys: nil)) ?? []
        for file in files where !live.contains(file.lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    static func outboxed() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: outbox, includingPropertiesForKeys: nil)) ?? []).sorted { $0.path < $1.path }
    }

    private static var legacy: URL { URL.applicationSupportDirectory.appending(path: "photos.json") }

    private static func file(for origin: String) -> URL {
        let folder = URL.applicationSupportDirectory.appending(path: "sync")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = String(origin.map { $0.isLetter || $0.isNumber ? $0 : "_" })
        return folder.appending(path: "\(name).json")
    }

    private static func load(_ origin: String) -> Ledger {
        if let data = try? Data(contentsOf: file(for: origin)), let ledger = try? JSONDecoder().decode(Ledger.self, from: data) {
            return ledger
        }

        var ledger = Ledger()
        if let data = try? Data(contentsOf: legacy), let old = try? JSONDecoder().decode(Ledger.self, from: data),
           old.origin == nil || old.origin == origin {
            ledger = old
            ledger.cellular = UserDefaults.standard.bool(forKey: "syncCellular")
            ledger.categories = UserDefaults.standard.stringArray(forKey: Category.key)
            ledger.offered = UserDefaults.standard.bool(forKey: "syncOffered")
            if ledger.lastTold?.contains("Domain") == true { ledger.lastTold = nil }
            try? FileManager.default.removeItem(at: legacy)
        }
        ledger.origin = origin
        return ledger
    }

    private func save() {
        guard let origin = ledger.origin, let data = try? JSONEncoder().encode(ledger) else { return }

        try? data.write(to: Self.file(for: origin), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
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

    func description(body: String, ticket: String? = nil, origin: String? = nil) -> String {
        let plain = switch self {
        case .photo(let identifier): "photo:\(identifier)|\(body)"
        case .memo(let name): "memo:\(name)|\(body)"
        }

        guard let origin else { return ticket.map { "\(plain)|\($0)" } ?? plain }

        return "\(plain)|\(ticket ?? Self.none)|\(origin)"
    }

    static let none = "-"
    static let part = "#"

    static func isPart(_ description: String?) -> Bool {
        ticket(of: description).map { $0.contains(part) } ?? false
    }

    static func upload(of description: String?) -> String? {
        ticket(of: description)?.split(separator: Character(part)).first.map(String.init)
    }

    static func origin(of description: String?) -> String? {
        description?.split(separator: "|").dropFirst(3).first.map(String.init)
    }

    static func body(of description: String?) -> String? {
        description?.split(separator: "|").dropFirst().first.map(String.init)
    }

    static func ticket(of description: String?) -> String? {
        description?.split(separator: "|").dropFirst(2).first.map(String.init).flatMap { $0 == none ? nil : $0 }
    }

    static func plain(_ description: String?) -> String? {
        description.map { text in
            let parts = text.split(separator: "|")
            let plain = parts.prefix(2).joined(separator: "|")
            return parts.count > 3 ? "\(plain)|\(none)|\(parts[3])" : plain
        }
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
