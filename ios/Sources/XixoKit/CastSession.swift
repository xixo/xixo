import Foundation
import Network

public struct CastDevice: Identifiable, Hashable, Sendable {
    public enum Kind: Sendable {
        case chromecast, sonos

        var service: String {
            switch self {
            case .chromecast: "_googlecast._tcp"
            case .sonos: "_sonos._tcp"
            }
        }
    }

    public let kind: Kind
    public let id: String
    public let name: String
    public let endpoint: NWEndpoint

    public init(kind: Kind, id: String, name: String, endpoint: NWEndpoint) {
        self.kind = kind
        self.id = id
        self.name = name
        self.endpoint = endpoint
    }

    public static func nearby(_ kind: Kind) -> AsyncStream<[CastDevice]> {
        AsyncStream { found in
            let browser = NWBrowser(for: .bonjourWithTXTRecord(type: kind.service, domain: nil), using: .tcp)
            browser.browseResultsChangedHandler = { results, _ in
                let held = results.compactMap { CastDevice($0, kind: kind) }.sorted { $0.id < $1.id }
                found.yield(Dictionary(held.map { (kind == .sonos ? $0.name : $0.id, $0) }) { first, _ in first }
                    .values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
            }
            found.onTermination = { _ in browser.cancel() }
            browser.start(queue: .global(qos: .userInitiated))
        }
    }

    public func session(rejoining: String? = nil) -> any SpeakerSession {
        switch kind {
        case .chromecast: CastSession(endpoint, rejoining: rejoining)
        case .sonos: SonosSession(endpoint, id: id)
        }
    }

    init?(_ result: NWBrowser.Result, kind: Kind) {
        guard case .service(let service, _, _, _) = result.endpoint else { return nil }
        var record = NWTXTRecord()
        if case .bonjour(let held) = result.metadata { record = held }

        switch kind {
        case .chromecast:
            self.init(kind: kind, id: record["id"] ?? service, name: record["fn"] ?? service, endpoint: result.endpoint)
        case .sonos:
            guard let (id, room) = Self.room(service) else { return nil }
            self.init(kind: kind, id: id, name: room, endpoint: result.endpoint)
        }
    }

    static func room(_ service: String) -> (String, String)? {
        let parts = service.split(separator: "@", maxSplits: 1).map(String.init)
        return parts.count == 2 && parts[0].hasPrefix("RINCON_") ? (parts[0], parts[1]) : nil
    }
}

public actor CastSession {
    static let receiverApp = "CC1AD845"
    static let batch = 20

    private enum Channel {
        static let connection = "urn:x-cast:com.google.cast.tp.connection"
        static let heartbeat = "urn:x-cast:com.google.cast.tp.heartbeat"
        static let receiver = "urn:x-cast:com.google.cast.receiver"
        static let media = "urn:x-cast:com.google.cast.media"
    }

    public nonisolated let events: AsyncStream<CastEvent>
    private let tell: AsyncStream<CastEvent>.Continuation
    private let line: NWConnection
    private let source = "sender-\(UUID().uuidString.prefix(8))"
    private let rejoining: String?

    private var session: String?
    private var transport: String?
    private var mediaSession: Double?
    private var held: (url: String?, duration: Double?) = (nil, nil)
    private var waiting: [[CastSong]] = []
    private var request = 0.0
    private var loading: Double?
    private var heard = Date()
    private var beat: Task<Void, Never>?
    private var over = false

    public init(_ endpoint: NWEndpoint, rejoining: String? = nil) {
        (events, tell) = AsyncStream.makeStream()
        self.rejoining = rejoining

        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_verify_block(tls.securityProtocolOptions, { _, _, done in done(true) }, .global())
        let tcp = NWProtocolTCP.Options()
        tcp.connectionTimeout = 8
        line = NWConnection(to: endpoint, using: NWParameters(tls: tls, tcp: tcp))
    }

    public func open() {
        line.stateUpdateHandler = { [weak self] state in
            Task { await self?.changed(state) }
        }
        line.start(queue: .global(qos: .userInitiated))
        heard = Date()
        beat = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                await self?.pulse()
            }
        }
    }

    public func close() {
        guard !over else { return }
        over = true
        beat?.cancel()
        line.cancel()
        tell.yield(.closed)
        tell.finish()
    }

    public func leave() async {
        if let session, !over {
            let goodbye = message("receiver-0", Channel.receiver, ["type": "STOP", "sessionId": .string(session)])
            await withCheckedContinuation { done in
                line.send(content: goodbye, completion: .contentProcessed { _ in done.resume() })
            }
        }
        close()
    }

    public func load(_ songs: [CastSong], from time: Double, repeating: CastRepeat) {
        guard let session, transport != nil, let first = songs.first else { return }
        let rest = Array(songs.dropFirst())
        waiting = stride(from: 0, to: rest.count, by: Self.batch).map { Array(rest[$0..<min($0 + Self.batch, rest.count)]) }
        mediaSession = nil
        held = (first.url.absoluteString, nil)
        loading = media([
            "type": "QUEUE_LOAD", "sessionId": .string(session), "startIndex": 0, "currentTime": .number(time),
            "repeatMode": .string(repeating.rawValue), "items": .array([first.item]),
        ])
    }

    public func play() { command("PLAY") }
    public func pause() { command("PAUSE") }
    public func seek(to time: Double) { command("SEEK", ["currentTime": .number(time)]) }
    public func repeats(_ repeating: CastRepeat) { command("QUEUE_UPDATE", ["repeatMode": .string(repeating.rawValue)]) }

    public func volume(_ level: Double) {
        send("receiver-0", Channel.receiver, ["type": "SET_VOLUME", "volume": ["level": .number(min(max(level, 0), 1))]])
    }

    private func command(_ type: String, _ more: [String: JSON] = [:]) {
        guard let mediaSession else { return }
        media(more.merging(["type": .string(type), "mediaSessionId": .number(mediaSession)]) { $1 })
    }

    @discardableResult
    private func media(_ body: [String: JSON]) -> Double? {
        guard let transport else { return nil }
        return send(transport, Channel.media, body)
    }

    @discardableResult
    private func send(_ destination: String, _ namespace: String, _ body: [String: JSON]) -> Double {
        let frame = message(destination, namespace, body)
        line.send(content: frame, completion: .contentProcessed { _ in })
        return request
    }

    private func message(_ destination: String, _ namespace: String, _ body: [String: JSON]) -> Data {
        request += 1
        var body = body
        if namespace == Channel.receiver || namespace == Channel.media { body["requestId"] = .number(request) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let payload = (try? encoder.encode(JSON.object(body))).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        return CastMessage(source: source, destination: destination, namespace: namespace, payload: payload).framed()
    }

    private func changed(_ state: NWConnection.State) {
        switch state {
        case .ready:
            listen()
            send("receiver-0", Channel.connection, ["type": "CONNECT"])
            if rejoining == nil {
                send("receiver-0", Channel.receiver, ["type": "LAUNCH", "appId": .string(Self.receiverApp)])
            } else {
                send("receiver-0", Channel.receiver, ["type": "GET_STATUS"])
            }
        case .failed, .cancelled:
            close()
        default:
            break
        }
    }

    private func pulse() {
        if Date().timeIntervalSince(heard) > 16 {
            close()
            return
        }
        guard case .ready = line.state else { return }
        send("receiver-0", Channel.heartbeat, ["type": "PING"])
    }

    private func listen() {
        line.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] header, _, _, _ in
            Task { await self?.read(header) }
        }
    }

    private func read(_ header: Data?) {
        guard let header, let length = CastMessage.length(header) else { return close() }
        line.receive(minimumIncompleteLength: length, maximumLength: length) { [weak self] body, _, _, _ in
            Task { await self?.received(body) }
        }
    }

    private func received(_ body: Data?) {
        guard !over, let body else { return close() }
        heard = Date()
        if let message = CastMessage(body: body), let said = try? JSONDecoder().decode(JSON.self, from: Data(message.payload.utf8)) {
            heed(message, said)
        }
        if !over { listen() }
    }

    private func heed(_ message: CastMessage, _ said: JSON) {
        switch (message.namespace, said["type"]?.text) {
        case (Channel.heartbeat, "PING"):
            send(message.source, Channel.heartbeat, ["type": "PONG"])
        case (Channel.connection, "CLOSE") where message.source == transport || message.source == "receiver-0":
            close()
        case (Channel.receiver, "RECEIVER_STATUS"):
            received(status: said["status"])
        case (Channel.receiver, "LAUNCH_ERROR"):
            tell.yield(.refused("The speaker could not start playing."))
            close()
        case (Channel.media, "MEDIA_STATUS"):
            received(media: said)
        case (Channel.media, "LOAD_FAILED"), (Channel.media, "INVALID_REQUEST"), (Channel.media, "LOAD_CANCELLED"):
            if said["type"]?.text != "LOAD_CANCELLED", said["requestId"]?.number == loading {
                tell.yield(.refused("The speaker could not play this song."))
            }
        default:
            break
        }
    }

    private func received(status: JSON?) {
        if let level = status?["volume"]?["level"]?.number { tell.yield(.volume(level)) }
        guard let status else { return }

        let running = status["applications"]?.list.first { $0["appId"]?.text == Self.receiverApp }
        if let session {
            if running?["sessionId"]?.text != session { close() }
            return
        }

        guard let found = running?["sessionId"]?.text, let address = running?["transportId"]?.text,
              rejoining == nil || rejoining == found else {
            if rejoining != nil { close() }
            return
        }
        session = found
        transport = address
        send(address, Channel.connection, ["type": "CONNECT"])
        tell.yield(.ready(session: found))
        if rejoining != nil { media(["type": "GET_STATUS"]) }
    }

    private func received(media said: JSON) {
        guard let status = said["status"]?.list.first else { return }
        if let loading {
            guard said["requestId"]?.number == loading || status["media"]?["contentId"]?.text == held.url else { return }
            self.loading = nil
        }
        if let session = status["mediaSessionId"]?.number { mediaSession = session }
        if let media = status["media"] {
            held = (media["contentId"]?.text ?? held.url, media["duration"]?.number)
        }
        guard let state = status["playerState"]?.text.flatMap(CastStatus.State.init) else { return }
        tell.yield(.status(CastStatus(state: state, idleReason: status["idleReason"]?.text, time: status["currentTime"]?.number ?? 0,
                                      duration: held.duration, url: held.url)))

        while !waiting.isEmpty, mediaSession != nil {
            command("QUEUE_INSERT", ["items": .array(waiting.removeFirst().map(\.item))])
        }
    }
}
