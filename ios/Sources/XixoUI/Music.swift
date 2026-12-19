import AVFoundation
import SwiftUI
import XixoKit
#if os(iOS)
import AVKit
import MediaPlayer
import UIKit
#endif

@MainActor
@Observable
final class Music {
    static let shared = Music()

    struct Track: Equatable, Identifiable {
        let media: Media
        let title: String
        var artist: String?
        var album: String?
        let thumbnail: String?

        var id: String { media.id }

        init(media: Media, title: String, artist: String? = nil, album: String? = nil, thumbnail: String?) {
            self.media = media
            self.title = title
            self.artist = artist
            self.album = album
            self.thumbnail = thumbnail
        }

        init?(_ song: Song, art: String? = nil) {
            guard let media = song.media, !media.gone else { return nil }
            self.init(media: media, title: song.title, artist: song.artist, album: song.album,
                      thumbnail: art ?? song.feed.thumbnailUrl)
        }
    }

    private(set) var track: Track?
    private(set) var queue: [Track] = []
    private(set) var index = 0
    private(set) var time = 0.0
    private(set) var duration = 0.0
    private(set) var playing = false
    private(set) var loading = false
    private(set) var failure: String?
    private(set) var artwork: Data?

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var statusObserver: NSKeyValueObservation?
    private var itemObserver: NSKeyValueObservation?
    private var art: Task<Void, Never>?
    private var recovered = Date.distantPast
    private var ended: Task<Void, Never>?
    private var commandsReady = false
    private var connection: Connection?

    var hasNext: Bool { index + 1 < queue.count }
    var hasPrevious: Bool { index > 0 }

    func play(_ media: Media, title: String, thumbnail: String?, connection: Connection) async {
        await play([Track(media: media, title: title, thumbnail: thumbnail)], at: 0, connection: connection)
    }

    func play(_ tracks: [Track], at place: Int, connection: Connection) async {
        guard tracks.indices.contains(place) else { return }
        if queue == tracks, index == place, player != nil {
            resume()
            return
        }
        stop()
        queue = tracks
        self.connection = connection
        await start(place)
    }

    func next() {
        guard hasNext else { return }
        Task { await start(index + 1) }
    }

    func previous() {
        if time > 3 || !hasPrevious {
            seek(to: 0)
            return
        }
        Task { await start(index - 1) }
    }

    private func start(_ place: Int, from resumed: Double = 0) async {
        guard queue.indices.contains(place), let connection else { return }
        unload()
        index = place
        let chosen = queue[place]
        let media = chosen.media
        let thumbnail = chosen.thumbnail
        track = chosen
        loading = true
        prepareCommands()
        publish()

        do {
            let token = try await connection.bearer()
            guard index == place, track == chosen, player == nil else { return }
            listening()
            let asset = AVURLAsset(url: connection.url(at: media.contentUrl),
                                   options: ["AVURLAssetHTTPHeaderFieldsKey": ["Authorization": "Bearer \(token)"]])
            let item = AVPlayerItem(asset: asset)
            let made = AVPlayer(playerItem: item)
            player = made
            watch(made, item: item)
            made.play()

            if let thumbnail {
                art = Task { [weak self] in
                    let found = try? await Images.shared.data(at: thumbnail, from: connection)
                    guard let self, self.player === made else { return }
                    self.artwork = found
                    self.publish()
                }
            }

            while item.status == .unknown {
                try? await Task.sleep(for: .milliseconds(150))
                if player !== made { return }
            }
            loading = false
            if item.status == .failed {
                failure = item.error?.localizedDescription ?? "xixo did not hand over the file."
                playing = false
                return
            }
            let known = (try? await item.asset.load(.duration).seconds) ?? 0
            if known.isFinite, known > 0 { duration = known }
            if resumed > 0 { seek(to: resumed) }
            publish()
        } catch {
            loading = false
            failure = error.localizedDescription
        }
    }

    func toggle() {
        playing ? pause() : resume()
    }

    func pause() {
        player?.pause()
    }

    func resume() {
        guard let player else { return }
        if duration > 0, time >= duration - 0.5 { player.seek(to: .zero) }
        listening()
        player.play()
    }

    private func listening() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, policy: .longFormAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
    }

    private func recover(_ item: AVPlayerItem) {
        guard player?.currentItem === item, duration > 0, Date().timeIntervalSince(recovered) > 30 else { return }
        recovered = Date()
        let place = index
        let reached = time
        Task { await start(place, from: reached) }
    }

    func skip(_ seconds: Double) {
        seek(to: min(max(0, time + seconds), duration > 0 ? duration : time + seconds))
    }

    func seek(to seconds: Double) {
        guard let player else { return }
        time = seconds
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in self?.publish() }
        }
    }

    private func unload() {
        player?.pause()
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        timeObserver = nil
        statusObserver = nil
        itemObserver = nil
        art?.cancel()
        art = nil
        ended?.cancel()
        ended = nil
        player = nil
        time = 0
        duration = 0
        playing = false
        loading = false
        failure = nil
        artwork = nil
    }

    func stop() {
        unload()
        track = nil
        queue = []
        index = 0
        connection = nil
        #if os(iOS)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    private func watch(_ player: AVPlayer, item: AVPlayerItem) {
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] now in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.time = now.seconds.isFinite ? now.seconds : 0
            }
        }
        statusObserver = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let now = player.timeControlStatus != .paused
            Task { @MainActor in
                guard let self, self.player === player else { return }
                self.playing = now
                self.publish()
            }
        }
        itemObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            guard item.status == .failed else { return }
            Task { @MainActor in self?.recover(item) }
        }
        ended = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: AVPlayerItem.didPlayToEndTimeNotification, object: item) {
                self?.finished()
            }
        }
    }

    private func finished() {
        if hasNext {
            next()
            return
        }
        playing = false
        player?.seek(to: .zero)
        time = 0
        publish()
    }

    #if os(iOS)
    nonisolated static func cover(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { @Sendable _ in image }
    }
    #endif

    private func publish() {
        #if os(iOS)
        guard let track else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: time,
            MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        if let artist = track.artist { info[MPMediaItemPropertyArtist] = artist }
        if let album = track.album { info[MPMediaItemPropertyAlbumTitle] = album }
        if queue.count > 1 {
            info[MPNowPlayingInfoPropertyPlaybackQueueIndex] = index
            info[MPNowPlayingInfoPropertyPlaybackQueueCount] = queue.count
        }
        if duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = duration }
        if let artwork, let image = UIImage(data: artwork) {
            info[MPMediaItemPropertyArtwork] = Self.cover(image)
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info

        let center = MPRemoteCommandCenter.shared()
        let listed = queue.count > 1
        center.nextTrackCommand.isEnabled = listed && hasNext
        center.previousTrackCommand.isEnabled = listed
        center.skipBackwardCommand.isEnabled = !listed
        center.skipForwardCommand.isEnabled = !listed
        #endif
    }

    private func prepareCommands() {
        #if os(iOS)
        guard !commandsReady else { return }
        commandsReady = true
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.toggle() }
            return .success
        }
        center.skipBackwardCommand.preferredIntervals = [15]
        center.skipBackwardCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.skip(-15) }
            return .success
        }
        center.skipForwardCommand.preferredIntervals = [30]
        center.skipForwardCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.skip(30) }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            MainActor.assumeIsolated { self?.seek(to: event.positionTime) }
            return .success
        }
        #endif
    }
}

struct MiniPlayer: View {
    let music: Music
    let open: () -> Void

    var body: some View {
        if let track = music.track {
            HStack(spacing: 12) {
                Button(action: open) {
                    HStack(spacing: 12) {
                        Cover(data: music.artwork, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                            if let artist = track.artist, music.failure == nil {
                                Text(artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            if let failure = music.failure {
                                Text(failure).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            } else if music.duration > 0 {
                                ProgressView(value: min(music.time, music.duration), total: music.duration)
                                    .tint(.primary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Now playing, \(track.title)")
                .accessibilityHint("Opens the player")

                if music.loading {
                    ProgressView().frame(width: 36, height: 36)
                } else {
                    Button { music.toggle() } label: {
                        Image(systemName: music.playing ? "pause.fill" : "play.fill")
                            .font(.title3)
                            .frame(width: 36, height: 36)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(music.playing ? "Pause" : "Play")
                }

                Button { music.stop() } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Stop")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.bottom, 4)
        }
    }
}

struct NowPlaying: View {
    let music: Music

    @Environment(\.dismiss) private var dismiss
    @State private var scrubbing: Double?

    var body: some View {
        VStack(spacing: 28) {
            Capsule().fill(.quaternary).frame(width: 36, height: 5).padding(.top, 8)

            Spacer(minLength: 0)

            Cover(data: music.artwork, size: 280)

            if let track = music.track {
                Text(track.title)
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 24)
                if let by = [track.artist, track.album].compactMap({ $0 }).joined(separator: " · ").nilIfEmpty {
                    Text(by)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .padding(.horizontal, 24)
                        .padding(.top, -20)
                }
            }

            if let failure = music.failure {
                Text(failure).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 24)
            }

            VStack(spacing: 6) {
                Slider(value: Binding(get: { scrubbing ?? music.time },
                                      set: { scrubbing = $0 }),
                       in: 0...max(music.duration, 1)) { editing in
                    if !editing, let scrubbing {
                        music.seek(to: scrubbing)
                        self.scrubbing = nil
                    }
                }
                .tint(.primary)
                HStack {
                    Text(Self.clock(scrubbing ?? music.time))
                    Spacer()
                    Text("-" + Self.clock(max(0, music.duration - (scrubbing ?? music.time))))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 28)
            .disabled(music.duration == 0)

            HStack(spacing: 48) {
                if music.queue.count > 1 {
                    Button { music.previous() } label: {
                        Image(systemName: "backward.fill").font(.title)
                    }
                    .accessibilityLabel("Previous track")
                } else {
                    Button { music.skip(-15) } label: {
                        Image(systemName: "gobackward.15").font(.title)
                    }
                    .accessibilityLabel("Back 15 seconds")
                }
                Button { music.toggle() } label: {
                    Image(systemName: music.playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 44))
                        .frame(width: 64, height: 64)
                }
                .accessibilityLabel(music.playing ? "Pause" : "Play")
                if music.queue.count > 1 {
                    Button { music.next() } label: {
                        Image(systemName: "forward.fill").font(.title)
                    }
                    .disabled(!music.hasNext)
                    .opacity(music.hasNext ? 1 : 0.3)
                    .accessibilityLabel("Next track")
                } else {
                    Button { music.skip(30) } label: {
                        Image(systemName: "goforward.30").font(.title)
                    }
                    .accessibilityLabel("Forward 30 seconds")
                }
            }
            .buttonStyle(.plain)

            #if os(iOS)
            RouteButton().frame(width: 44, height: 44)
            #endif

            Spacer(minLength: 0)
        }
        .padding(.bottom, 24)
        .onChange(of: music.track == nil) { _, gone in if gone { dismiss() } }
    }

    static func clock(_ seconds: Double) -> String {
        let total = Int(seconds.isFinite ? seconds : 0)
        let hours = total / 3600, minutes = (total % 3600) / 60, rest = total % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
    }
}

struct Cover: View {
    let data: Data?
    let size: CGFloat

    var body: some View {
        Group {
            if let data, let image = Image(data: data) {
                image.resizable().scaledToFill()
            } else {
                ZStack {
                    Rectangle().fill(.quaternary)
                    Image(systemName: "waveform")
                        .font(.system(size: size * 0.4, weight: .light))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size > 100 ? 16 : 8, style: .continuous))
        .accessibilityHidden(true)
    }
}

#if os(iOS)
private struct RouteButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .label
        view.activeTintColor = .label
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}
#endif

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
