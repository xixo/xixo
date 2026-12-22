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
    private var mark: (time: Double, at: Date)
    private var session: (any SpeakerSession)?
    private var events: Task<Void, Never>?
    private var joined: String?
    private var loaded = false
    private var away = false
    private var stopped = false

    init(_ media: Media, title: String, on device: CastDevice, from time: Double, connection: Connection) {
        self.media = media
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
            await session.load([CastSong(url: connection.url(at: link.url), contentType: link.contentType, title: title, video: true)],
                               from: mark.time, repeating: .off)
        } catch {
            failure = error.localizedDescription
        }
    }
}

struct CastingView: View {
    let cast: VideoCast

    @State private var scrubbed: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(spacing: 20) {
                Image(systemName: "tv")
                    .font(.system(size: 56, weight: .light))
                    .foregroundStyle(.white.opacity(0.7))
                Text(cast.finished ? "Finished on \(cast.device.name)" : "Playing on \(cast.device.name)")
                    .font(.headline)
                    .foregroundStyle(.white)

                if let failure = cast.failure {
                    Text(failure)
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                } else {
                    let reached = scrubbed ?? cast.time
                    Slider(value: Binding(get: { reached }, set: { scrubbed = $0 }), in: 0...max(cast.duration, 1)) { editing in
                        if !editing, let wanted = scrubbed {
                            cast.seek(to: wanted)
                            scrubbed = nil
                        }
                    }
                    .tint(.white)
                    .disabled(cast.duration <= 0)
                    .accessibilityLabel("Place in the video")
                    HStack {
                        Text(Scrubber.clock(reached))
                        Spacer()
                        Text(cast.duration > 0 ? Scrubber.clock(cast.duration) : "")
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.7))

                    Button { cast.toggle() } label: {
                        Image(systemName: cast.state == .playing ? "pause.fill" : "play.fill")
                            .font(.system(size: 34))
                            .foregroundStyle(.white)
                            .frame(width: 72, height: 72)
                    }
                    .accessibilityLabel(cast.state == .playing ? "Pause" : "Play")
                    .overlay { if cast.state == .loading || cast.state == .buffering { ProgressView().tint(.white).offset(y: 52) } }
                }
            }
            .padding(32)
            .frame(maxWidth: 520)
        }
    }
}

#if os(iOS)
struct ScreensView: View {
    let showing: CastDevice?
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
                    row("This \(UIDevice.current.model)", "iphone", on: showing == nil) { chosen(nil) }
                    ForEach(shown) { device in
                        row(device.name, "tv", on: showing?.id == device.id) { chosen(device) }
                    }
                    if shown.isEmpty, !looked {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Looking for TVs").foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    if shown.isEmpty, looked {
                        Text("No Chromecast found. Check that your phone is on the same Wi-Fi, and that xixo is on under Settings, Privacy & Security, Local Network. For AirPlay, use the button in the video's own controls.")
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
