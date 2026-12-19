import Foundation
import Network

public protocol SpeakerSession: AnyObject, Sendable {
    nonisolated var events: AsyncStream<CastEvent> { get }

    func open() async
    func close() async
    func leave() async
    func load(_ songs: [CastSong], from time: Double, repeating: CastRepeat) async
    func play() async
    func pause() async
    func seek(to time: Double) async
    func repeats(_ repeating: CastRepeat) async
    func volume(_ level: Double) async
}

extension CastSession: SpeakerSession {}

public struct SonosPlayer: Equatable, Sendable {
    public let id: String
    public let host: String

    public static func coordinator(of id: String, in state: String) -> SonosPlayer? {
        for group in MarkupReader.read(state).filter({ $0.name == "ZoneGroup" }) {
            let members = group.inside.filter { $0.name == "ZoneGroupMember" }
            guard members.contains(where: { $0.attributes["UUID"] == id || $0.inside.contains { $0.attributes["UUID"] == id } }),
                  let leader = members.first(where: { $0.attributes["UUID"] == group.attributes["Coordinator"] }),
                  let found = leader.attributes["UUID"], let host = leader.attributes["Location"].flatMap(URL.init)?.host() else { continue }
            return SonosPlayer(id: found, host: host)
        }
        return nil
    }
}

public struct SonosCall: Sendable {
    public enum Service: String, Sendable {
        case transport = "AVTransport"
        case rendering = "RenderingControl"
        case topology = "ZoneGroupTopology"

        var path: String {
            switch self {
            case .transport, .rendering: "/MediaRenderer/\(rawValue)/Control"
            case .topology: "/ZoneGroupTopology/Control"
            }
        }
    }

    public struct Refused: Error, Equatable {
        public let code: Int
    }

    var service: Service
    var action: String
    var arguments: [(String, String)]

    public init(_ service: Service, _ action: String, _ arguments: [(String, String)] = []) {
        self.service = service
        self.action = action
        self.arguments = service == .topology ? arguments : [("InstanceID", "0")] + arguments
    }

    public var body: String {
        let urn = "urn:schemas-upnp-org:service:\(service.rawValue):1"
        let told = arguments.map { "<\($0)>\($1.escapedMarkup)</\($0)>" }.joined()
        return #"<?xml version="1.0" encoding="utf-8"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body>"#
            + #"<u:\#(action) xmlns:u="\#(urn)">\#(told)</u:\#(action)></s:Body></s:Envelope>"#
    }

    public func request(to host: String) -> Data {
        let body = Data(body.utf8)
        let head = [
            "POST \(service.path) HTTP/1.1", "HOST: \(host):\(SonosSession.port)", "CONNECTION: close",
            #"CONTENT-TYPE: text/xml; charset="utf-8""#, "CONTENT-LENGTH: \(body.count)",
            #"SOAPACTION: "urn:schemas-upnp-org:service:\#(service.rawValue):1#\#(action)""#, "", "",
        ].joined(separator: "\r\n")
        return Data(head.utf8) + body
    }
}

public struct SonosReply: Sendable {
    public let status: Int
    public let body: String

    public init?(_ data: Data) {
        guard let split = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let lines = String(decoding: data[..<split.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        guard let code = lines.first?.split(separator: " ").dropFirst().first.flatMap({ Int($0) }) else { return nil }
        status = code

        var rest = Data(data[split.upperBound...])
        if lines.contains(where: { $0.lowercased().hasPrefix("transfer-encoding:") && $0.lowercased().contains("chunked") }) {
            guard let joined = Self.unchunked(rest) else { return nil }
            rest = joined
        }
        body = String(decoding: rest, as: UTF8.self)
    }

    public func values() throws -> [String: String] {
        let found = Dictionary(MarkupReader.read(body).flatMap(\.all).map { ($0.name, $0.text) }) { first, _ in first }
        guard status == 200 else { throw SonosCall.Refused(code: found["errorCode"].flatMap { Int($0) } ?? status) }
        return found
    }

    private static func unchunked(_ data: Data) -> Data? {
        var left = data[...]
        var whole = Data()
        while let line = left.range(of: Data("\r\n".utf8)) {
            let size = String(decoding: left[left.startIndex..<line.lowerBound], as: UTF8.self).split(separator: ";").first ?? ""
            guard let count = Int(size, radix: 16), count >= 0, count <= left.distance(from: line.upperBound, to: left.endIndex) else { return nil }
            if count == 0 { return whole }
            let end = left.index(line.upperBound, offsetBy: count)
            whole.append(left[line.upperBound..<end])
            left = left[end...].dropFirst(2)
        }
        return nil
    }
}

public struct Markup: Sendable {
    public var name: String
    public var attributes: [String: String]
    public var text = ""
    public var children: [Markup] = []

    public var inside: [Markup] { children.flatMap(\.all) }
    public var all: [Markup] { [self] + inside }
}

final class MarkupReader: NSObject, XMLParserDelegate {
    private var open = [Markup(name: "", attributes: [:])]

    static func read(_ text: String) -> [Markup] {
        let reader = MarkupReader()
        let parser = XMLParser(data: Data(text.utf8))
        parser.shouldResolveExternalEntities = false
        parser.delegate = reader
        parser.parse()
        return reader.open[0].inside
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
        guard open.count < 40 else { return parser.abortParsing() }
        open.append(Markup(name: name.split(separator: ":").last.map(String.init) ?? name, attributes: attributes))
    }

    func parser(_ parser: XMLParser, foundCharacters found: String) {
        open[open.count - 1].text += found
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let done = open.removeLast()
        open[open.count - 1].children.append(done)
    }
}

extension String {
    var escapedMarkup: String {
        var made = ""
        for character in unicodeScalars {
            switch character {
            case "&": made += "&amp;"
            case "<": made += "&lt;"
            case ">": made += "&gt;"
            case "\"": made += "&quot;"
            case "\t", "\n", "\r": made += " "
            case let held where held.value < 0x20: break
            default: made.unicodeScalars.append(character)
            }
        }
        return made
    }
}

extension CastSong {
    var didl: String {
        var told = "<dc:title>\(title.escapedMarkup)</dc:title><upnp:class>object.item.audioItem.musicTrack</upnp:class>"
        if let artist { told += "<dc:creator>\(artist.escapedMarkup)</dc:creator>" }
        if let album { told += "<upnp:album>\(album.escapedMarkup)</upnp:album>" }
        if let cover { told += "<upnp:albumArtURI>\(cover.absoluteString.escapedMarkup)</upnp:albumArtURI>" }
        told += "<res protocolInfo=\"http-get:*:\(contentType.escapedMarkup):*\">\(url.absoluteString.escapedMarkup)</res>"
        return "<DIDL-Lite xmlns:dc=\"http://purl.org/dc/elements/1.1/\" xmlns:upnp=\"urn:schemas-upnp-org:metadata-1-0/upnp/\" "
            + "xmlns=\"urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/\"><item id=\"-1\" parentID=\"-1\" restricted=\"true\">\(told)</item></DIDL-Lite>"
    }
}

public actor SonosSession: SpeakerSession {
    static let port: UInt16 = 1400
    static let batch = 16
    public static let stopped = "STOPPED"
    private static let nearEnd = 10.0

    public nonisolated let events: AsyncStream<CastEvent>
    private let tell: AsyncStream<CastEvent>.Continuation
    private let endpoint: NWEndpoint
    private let id: String

    private var speaker: String?
    private var leader: SonosPlayer?
    private var watching: Task<Void, Never>?
    private var loads = 0
    private var loading = false
    private var ours: Set<String> = []
    private var last: (url: String, duration: Double?, time: Double, at: Date)?
    private var wasPlaying = false
    private var over = false

    public init(_ endpoint: NWEndpoint, id: String) {
        (events, tell) = AsyncStream.makeStream()
        self.endpoint = endpoint
        self.id = id
    }

    public func open() async {
        guard let host = await Self.address(of: endpoint) else { return close() }
        speaker = host
        do {
            let state = try await ask(host, SonosCall(.topology, "GetZoneGroupState"))["ZoneGroupState"] ?? ""
            leader = SonosPlayer.coordinator(of: id, in: state) ?? SonosPlayer(id: id, host: host)
        } catch {
            return close()
        }
        guard !over, let leader else { return }
        await hearVolume()
        tell.yield(.ready(session: leader.id))
        watching = Task { [weak self] in
            var missed = 0, turn = 0
            while !Task.isCancelled {
                guard let self else { return }
                missed = await self.look() ? 0 : missed + 1
                if missed >= 4 { return await self.close() }
                turn += 1
                if turn % 5 == 0 { await self.hearVolume() }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    public func close() {
        guard !over else { return }
        over = true
        loads += 1
        watching?.cancel()
        tell.yield(.closed)
        tell.finish()
    }

    public func leave() async {
        watching?.cancel()
        loads += 1
        if !over, let last, ours.contains(last.url) { _ = try? await transport("Stop") }
        close()
    }

    public func load(_ songs: [CastSong], from time: Double, repeating: CastRepeat) async {
        guard let leader, let first = songs.first, !over else { return }
        loads += 1
        let mine = loads
        loading = true
        ours.formUnion(songs.map(\.url.absoluteString))
        last = (first.url.absoluteString, nil, time, Date())

        do {
            _ = try? await transport("Stop")
            guard loads == mine else { return }
            _ = try? await transport("RemoveAllTracksFromQueue")
            guard loads == mine else { return }
            try await transport("AddURIToQueue", [
                ("EnqueuedURI", first.url.absoluteString), ("EnqueuedURIMetaData", first.didl),
                ("DesiredFirstTrackNumberEnqueued", "0"), ("EnqueueAsNext", "0"),
            ])
            guard loads == mine else { return }
            try await transport("SetAVTransportURI", [("CurrentURI", "x-rincon-queue:\(leader.id)#0"), ("CurrentURIMetaData", "")])
            guard loads == mine else { return }
            await repeats(repeating)
            try await transport("Play", [("Speed", "1")])
            guard loads == mine else { return }
            if time > 1 { await seek(to: time) }
            loading = false
        } catch {
            guard loads == mine else { return }
            loading = false
            let code = (error as? SonosCall.Refused)?.code
            tell.yield(.refused(code == 714 ? "Sonos cannot play this kind of file." : "Sonos could not play this song."))
            return
        }

        let rest = Array(songs.dropFirst())
        for start in stride(from: 0, to: rest.count, by: Self.batch) {
            guard loads == mine else { return }
            let some = rest[start..<min(start + Self.batch, rest.count)]
            _ = try? await transport("AddMultipleURIsToQueue", [
                ("UpdateID", "0"), ("NumberOfURIs", String(some.count)),
                ("EnqueuedURIs", some.map(\.url.absoluteString).joined(separator: " ")),
                ("EnqueuedURIsMetaData", some.map(\.didl).joined(separator: " ")),
                ("ContainerURI", ""), ("ContainerMetaData", ""),
                ("DesiredFirstTrackNumberEnqueued", "0"), ("EnqueueAsNext", "0"),
            ])
        }
    }

    public func play() async { await press("Play", [("Speed", "1")]) }
    public func pause() async { await press("Pause") }

    public func seek(to time: Double) async {
        await press("Seek", [("Unit", "REL_TIME"), ("Target", Self.clock(time))])
    }

    public func repeats(_ repeating: CastRepeat) async {
        let mode = switch repeating {
        case .off: "NORMAL"
        case .all: "REPEAT_ALL"
        case .one: "REPEAT_ONE"
        }
        await press("SetPlayMode", [("NewPlayMode", mode)])
    }

    public func volume(_ level: Double) async {
        guard let speaker else { return }
        _ = try? await ask(speaker, SonosCall(.rendering, "SetVolume", [
            ("Channel", "Master"), ("DesiredVolume", String(Int((min(max(level, 0), 1) * 100).rounded()))),
        ]))
    }

    public static func clock(_ seconds: Double) -> String {
        let total = Int(max(0, seconds.isFinite ? seconds : 0))
        return String(format: "%d:%02d:%02d", total / 3600, total % 3600 / 60, total % 60)
    }

    public static func seconds(_ clock: String?) -> Double? {
        let parts = (clock ?? "").split(separator: ":").map { Double($0) }
        guard parts.count == 3, let hours = parts[0], let minutes = parts[1], let seconds = parts[2] else { return nil }
        return hours * 3600 + minutes * 60 + seconds
    }

    private func press(_ action: String, _ arguments: [(String, String)] = []) async {
        _ = try? await transport(action, arguments)
        if !loading { _ = await look() }
    }

    @discardableResult
    private func transport(_ action: String, _ arguments: [(String, String)] = []) async throws -> [String: String] {
        guard let leader else { throw URLError(.notConnectedToInternet) }
        return try await ask(leader.host, SonosCall(.transport, action, arguments))
    }

    private func hearVolume() async {
        guard let speaker, let said = try? await ask(speaker, SonosCall(.rendering, "GetVolume", [("Channel", "Master")])),
              let level = said["CurrentVolume"].flatMap(Double.init), !over else { return }
        tell.yield(.volume(level / 100))
    }

    private var ended: String {
        guard let last, let duration = last.duration, duration > 0 else { return "FINISHED" }
        return Self.ended(at: last.time + Date().timeIntervalSince(last.at), of: duration)
    }

    static func ended(at time: Double, of duration: Double) -> String {
        time >= duration - nearEnd ? "FINISHED" : stopped
    }

    private func look() async -> Bool {
        guard !loading else { return true }
        let mine = loads
        guard let state = try? await transport("GetTransportInfo"), let place = try? await transport("GetPositionInfo") else { return false }
        guard !over, !loading, loads == mine else { return true }

        let url = place["TrackURI"] ?? ""
        let time = Self.seconds(place["RelTime"]) ?? 0
        let duration = Self.seconds(place["TrackDuration"])
        let status = state["CurrentTransportStatus"] ?? "OK"

        switch state["CurrentTransportState"] {
        case "PLAYING", "TRANSITIONING", "PAUSED_PLAYBACK":
            last = (url, duration, time, Date())
            wasPlaying = true
            let now: CastStatus.State = state["CurrentTransportState"] == "PLAYING" ? .playing
                : state["CurrentTransportState"] == "TRANSITIONING" ? .buffering : .paused
            tell.yield(.status(CastStatus(state: now, time: time, duration: duration, url: url)))
        case "STOPPED" where wasPlaying || status != "OK":
            wasPlaying = false
            tell.yield(.status(CastStatus(state: .idle, idleReason: status == "OK" ? ended : "ERROR", time: 0,
                                          duration: last?.duration, url: last?.url)))
        default:
            break
        }
        return true
    }

    private func ask(_ host: String, _ call: SonosCall) async throws -> [String: String] {
        let data = try await Self.exchange(call.request(to: host), with: host)
        guard let reply = SonosReply(data) else { throw URLError(.badServerResponse) }
        return try reply.values()
    }

    private static func wired() -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.connectionTimeout = 5
        let parameters = NWParameters(tls: nil, tcp: tcp)
        (parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
        return parameters
    }

    static func address(of endpoint: NWEndpoint) async -> String? {
        let line = NWConnection(to: endpoint, using: wired())
        defer { line.cancel() }
        return try? await limited(line) { done in
            line.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    guard case .hostPort(.ipv4(let host), _) = line.currentPath?.remoteEndpoint else {
                        return done(.failure(URLError(.cannotFindHost)))
                    }
                    done(.success(host.rawValue.map(String.init).joined(separator: ".")))
                case .failed(let error), .waiting(let error): done(.failure(error))
                case .cancelled: done(.failure(URLError(.timedOut)))
                default: break
                }
            }
            line.start(queue: .global(qos: .userInitiated))
        }
    }

    private static func exchange(_ request: Data, with host: String) async throws -> Data {
        let line = NWConnection(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port)!, using: wired())
        defer { line.cancel() }
        return try await limited(line) { done in
            @Sendable func read(_ held: Data) {
                line.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, ended, error in
                    let whole = held + (data ?? Data())
                    if ended || (error != nil && !whole.isEmpty) { return done(.success(whole)) }
                    if let error { return done(.failure(error)) }
                    if whole.count > 1024 * 1024 { return done(.failure(URLError(.dataLengthExceedsMaximum))) }
                    read(whole)
                }
            }
            line.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    line.send(content: request, completion: .contentProcessed { if let error = $0 { done(.failure(error)) } })
                    read(Data())
                case .failed(let error), .waiting(let error): done(.failure(error))
                case .cancelled: done(.failure(URLError(.timedOut)))
                default: break
                }
            }
            line.start(queue: .global(qos: .userInitiated))
        }
    }

    private static func limited<Value: Sendable>(_ line: NWConnection,
                                                 _ work: (@escaping @Sendable (Result<Value, Error>) -> Void) -> Void) async throws -> Value {
        let once = Once()
        return try await withCheckedThrowingContinuation { waiting in
            DispatchQueue.global().asyncAfter(deadline: .now() + 8) { if !once.done { line.cancel() } }
            work { result in if once.first() { waiting.resume(with: result) } }
        }
    }
}

private final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var used = false

    var done: Bool { lock.withLock { used } }

    func first() -> Bool {
        lock.withLock {
            defer { used = true }
            return !used
        }
    }
}
