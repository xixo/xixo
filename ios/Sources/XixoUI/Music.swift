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
    private(set) var lined = PlayQueue<Track>()
    private(set) var time = 0.0
    private(set) var duration = 0.0
    private(set) var playing = false
    private(set) var loading = false
    private(set) var failure: String?
    private(set) var artwork: Data?
    private(set) var tone: Tone?

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var statusObserver: NSKeyValueObservation?
    private var itemObserver: NSKeyValueObservation?
    private var art: Task<Void, Never>?
    private var recovered = Date.distantPast
    private var ended: Task<Void, Never>?
    private var commandsReady = false
    private var connection: Connection?
    private var turn = 0

    var queue: [Track] { lined.items }
    var index: Int { lined.index }
    var hasNext: Bool { lined.next != nil }
    var hasPrevious: Bool { lined.previous != nil }
    var listed: Bool { lined.source.count > 1 }
    var shuffled: Bool { lined.shuffled }
    var repeats: PlayQueue<Track>.Repeats { lined.repeats }

    func holds(_ tracks: [Track]) -> Bool { !tracks.isEmpty && lined.source == tracks }

    func shuffle() {
        lined.shuffle(!lined.shuffled)
        publish()
    }

    func repeatNext() {
        lined.repeats = lined.repeats.after
        publish()
    }

    func jump(to place: Int) {
        Task { await start(place) }
    }

    func play(_ media: Media, title: String, thumbnail: String?, connection: Connection) async {
        await play([Track(media: media, title: title, thumbnail: thumbnail)], at: 0, connection: connection)
    }

    func play(_ tracks: [Track], at place: Int?, connection: Connection) async {
        guard !tracks.isEmpty, place.map(tracks.indices.contains) ?? true else { return }
        if holds(tracks), player != nil, failure == nil, place.map({ tracks[$0] == track }) ?? true {
            resume()
            return
        }
        stop()
        lined.load(tracks, at: place)
        self.connection = connection
        await start(lined.index)
    }

    func next() {
        guard let place = lined.next else { return }
        jump(to: place)
    }

    func previous() {
        guard time <= 3, let place = lined.previous else {
            seek(to: 0)
            return
        }
        jump(to: place)
    }

    private func start(_ place: Int, from resumed: Double = 0) async {
        guard queue.indices.contains(place), let connection else { return }
        unload()
        lined.move(to: place)
        let mine = turn
        let chosen = queue[place]
        let media = chosen.media
        let thumbnail = chosen.thumbnail
        track = chosen
        loading = true
        prepareCommands()
        publish()

        do {
            let token = try await connection.bearer()
            guard turn == mine else { return }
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
                    if let found {
                        let tone = await Task.detached { Tone(found) }.value
                        if self.player === made { self.tone = tone }
                    }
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
            guard turn == mine else { return }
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
        turn += 1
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
        tone = nil
    }

    func stop() {
        unload()
        track = nil
        lined.load([])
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
        if lined.repeats == .one {
            player?.seek(to: .zero)
            time = 0
            player?.play()
            publish()
            return
        }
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
