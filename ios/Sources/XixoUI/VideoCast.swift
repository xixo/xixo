import SwiftUI
import XixoKit

@MainActor
@Observable
final class VideoCast {
    let device: CastDevice

    private(set) var state: CastStatus.State = .loading
    private(set) var duration: Double = 0
    private(set) var failure: String?
    private(set) var finished = false

    private let media: Media
    private let title: String
    private let connection: Connection
    private let size: VideoSize
    private var mark: (time: Double, at: Date)
    private var session: (any SpeakerSession)?
    private var events: Task<Void, Never>?
    private var joined: String?
    private var loaded = false
    private var away = false
    private var stopped = false

    init(_ media: Media, title: String, on device: CastDevice, from time: Double, connection: Connection, size: VideoSize = .auto) {
        self.media = media
        self.size = size
        self.title = title
        self.device = device
        self.connection = connection
        mark = (time, Date())
        join()
    }

    var time: Double {
        guard state == .playing else { return mark.time }
        let reached = mark.time + Date().timeIntervalSince(mark.at)

        return duration > 0 ? min(reached, duration) : reached
    }

    var playing: Bool { state == .playing || state == .buffering || state == .loading }

    func toggle() {
        guard let session, failure == nil else { return }
        let wasPlaying = state == .playing
        mark = (time, Date())
        state = wasPlaying ? .paused : .playing
        Task { wasPlaying ? await session.pause() : await session.play() }
    }

    func seek(to wanted: Double) {
        guard let session else { return }
        mark = (wanted, Date())
        Task { await session.seek(to: wanted) }
    }

    func stop() async -> Double {
        let reached = time
        stopped = true
        events?.cancel()
        await session?.leave()
        session = nil

        return reached
    }

    func left() {
        if session != nil { away = true }
    }

    func returned() {
        guard away, !stopped else { return }
        away = false
        join(again: joined)
    }

    private func join(again: String? = nil) {
        events?.cancel()
        if let old = session { Task { await old.close() } }
        let made = device.session(rejoining: again)
        session = made
        events = Task { [weak self] in
            await made.open()
            for await event in made.events {
                guard !Task.isCancelled, let self, self.session === made else { return }
                await self.heard(event)
            }
        }
    }

    private func heard(_ event: CastEvent) async {
        switch event {
        case .ready(let session):
            joined = session
            if !loaded { await load() }
        case .status(let status):
            state = status.state
            mark = (status.time, Date())
            if let length = status.duration, length > 0 { duration = length }
            if status.state == .idle, status.idleReason == "FINISHED" { finished = true }
            if status.state == .idle, status.idleReason == "ERROR" { failure = "\(device.name) could not play this video." }
        case .refused(let why):
            failure = why
        case .closed:
            guard !away, !stopped else { return }
            if loaded, let joined {
                join(again: joined)
                self.joined = nil
            } else {
                failure = "\(device.name) stopped answering."
            }
        case .volume:
            break
        }
    }

    private func load() async {
        guard let session else { return }

        do {
            let links = try await connection.run(Operations.castLinks, .init(paths: [media.contentUrl])).castLinks
            guard let link = links.first else {
                failure = "xixo could not make a link to play this."
                return
            }
            loaded = true
            await session.load([CastSong(url: connection.url(at: link.url(at: size)), contentType: link.contentType, title: title, video: true)],
                               from: mark.time, repeating: .off)
        } catch {
            failure = error.localizedDescription
        }
    }
}

#if os(iOS)
struct ScreensView: View {
    let showing: CastDevice?
    var airPlaying = false
    let chosen: (CastDevice?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var nearby: [CastDevice] = []
    @State private var looked = false

    private var shown: [CastDevice] {
        guard let showing, !nearby.contains(where: { $0.id == showing.id }) else { return nearby }
        return [showing] + nearby
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row("This \(UIDevice.current.model)", "iphone", on: showing == nil && !airPlaying) { chosen(nil) }
                    ForEach(shown) { device in
                        row(device.name, "tv", on: showing?.id == device.id) { chosen(device) }
                    }
                    HStack {
                        Label("AirPlay", systemImage: "airplay.video").fontWeight(airPlaying ? .semibold : .regular)
                        Spacer()
                        if airPlaying { Image(systemName: "checkmark").fontWeight(.semibold) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay { RouteButton() }
                    .accessibilityAddTraits(airPlaying ? .isSelected : [])
                    if shown.isEmpty, !looked {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Looking for TVs").foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    if shown.isEmpty, looked {
                        Text("No Chromecast found. Check that your phone is on the same Wi-Fi, and that xixo is on under Settings, Privacy & Security, Local Network.")
                    }
                }
            }
            .navigationTitle("Play on")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .tint(.primary)
        .presentationDetents([.medium, .large])
        .task {
            for await found in CastDevice.nearby(.chromecast) { nearby = found }
        }
        .task {
            try? await Task.sleep(for: .seconds(6))
            looked = true
        }
    }

    private func row(_ name: String, _ symbol: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            action()
            dismiss()
        } label: {
            HStack {
                Label(name, systemImage: symbol).fontWeight(on ? .semibold : .regular)
                Spacer()
                if on { Image(systemName: "checkmark").fontWeight(.semibold) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
#endif
