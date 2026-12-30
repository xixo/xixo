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

    struct Spot: Equatable {
        let episode: String
        let place: Double
        let finished: Bool
    }

    enum Sleep: Equatable {
        case at(Date)
        case episodeEnd
    }

    static let naps = [5, 15, 30, 45, 60]
    static let speeds = [1.0, 1.25, 1.5, 1.75, 2.0]
    private static let keepEvery = 15.0

    struct Track: Equatable, Identifiable {
        static func == (one: Track, other: Track) -> Bool {
            one.media == other.media && one.title == other.title && one.artist == other.artist
                && one.album == other.album && one.thumbnail == other.thumbnail && one.spot?.episode == other.spot?.episode
        }

        let media: Media
        let title: String
        var artist: String?
        var album: String?
        let thumbnail: String?
        var spot: Spot?
        var albumKey: String?
        var show: Podcast?
        var song: String?

        var symbol: String { spot == nil ? "music.note" : "mic" }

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
            albumKey = song.albumKey
            self.song = song.id
        }

        init(_ episode: Episode, of show: Podcast, art: String?) {
            self.init(media: episode.media, title: episode.title, artist: show.title, thumbnail: art)
            spot = Spot(episode: episode.id, place: episode.place, finished: episode.finished)
            self.show = show
        }
    }

    private(set) var track: Track?
    private var hearing: Hearing?
    private(set) var lined = PlayQueue<Track>()
    private(set) var time = 0.0
    private(set) var duration = 0.0
    private(set) var playing = false
    private(set) var loading = false
    private(set) var failure: String?
    private(set) var artwork: Data?
    private(set) var tone: Tone?

    private(set) var speed = Music.speeds.first { $0 == UserDefaults.standard.double(forKey: "podcastSpeed") } ?? 1.0
    private(set) var kept = 0
    private(set) var detail: EpisodeDetail?
    private(set) var skipped: Skips.Jump?
    private(set) var sleep: Sleep?
    private(set) var skipsAds = UserDefaults.standard.object(forKey: "podcastSkipsAds") as? Bool ?? true
    private(set) var skipsSilence = UserDefaults.standard.bool(forKey: "podcastSkipsSilence")
    private var skips = Skips()
    private var skipObserver: Any?
    private var skipNote: Task<Void, Never>?
    private var sleeping: Task<Void, Never>?
    private var learning: Task<Void, Never>?
    private var following: Task<Void, Never>?
    private var wanted: Double?
    private var places = EpisodePlaces()
    private var player: AVPlayer?
    private var timeObserver: Any?
    private var statusObserver: NSKeyValueObservation?
    private var itemObserver: NSKeyValueObservation?
    private var art: Task<Void, Never>?
    private var recovered = Date.distantPast
    private var opening: Opening?
    private var ended: Task<Void, Never>?
    private var commandsReady = false
    private(set) var connection: Connection?
    private var turn = 0

    private(set) var speaker: CastDevice?
    private(set) var volume = 1.0
    private var cast: (any SpeakerSession)?
    private var castEvents: Task<Void, Never>?
    private var castSession: String?
    private var castPlaces: [String: Int] = [:]
    private var castWhole = false
    private var castClock: Task<Void, Never>?
    private var castMark = (time: 0.0, at: Date())
    private var castAway = false
    private var castResume: (place: Int, time: Double)?
    private var castTried = false
    private var castDone = false
    private static let castMost = 100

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
        if cast != nil { recast() }
    }

    func line(_ tracks: [Track], next: Bool, connection: Connection) async {
        guard !tracks.isEmpty else { return }
        guard track != nil, lined.current != nil, failure == nil else {
            await play(tracks, at: 0, connection: connection)
            return
        }

        lined.add(tracks, next: next)
        requeued()
    }

    func drop(at place: Int) {
        lined.remove(at: place)
        requeued()
    }

    private func requeued() {
        publish()
        if cast != nil { recast() }
    }

    func repeatNext() {
        lined.repeats = lined.repeats.after
        publish()
        if let cast {
            if (lined.repeats == .all && !castWhole) || (lined.repeats == .off && castWhole && index > 0) {
                recast()
            } else {
                let repeating = castRepeat
                Task { await cast.repeats(repeating) }
            }
        }
    }

    func jump(to place: Int) {
        Task { await start(place) }
    }

    func play(_ media: Media, title: String, thumbnail: String?, connection: Connection) async {
        await play([Track(media: media, title: title, thumbnail: thumbnail)], at: 0, connection: connection)
    }

    func play(_ episode: Episode, of show: Podcast, art: String? = nil, from moment: Double? = nil, connection: Connection) async {
        let track = Track(episode, of: show, art: art ?? show.artUrl)
        if let moment, self.track?.id == track.id, player != nil || cast != nil, failure == nil, !loading {
            seek(to: moment)
            resume()
            return
        }
        wanted = moment
        await play([track], at: 0, connection: connection)
        wanted = nil
    }

    func play(_ tracks: [Track], at place: Int?, connection: Connection) async {
        guard !tracks.isEmpty, place.map(tracks.indices.contains) ?? true else { return }
        if holds(tracks), player != nil || cast != nil, failure == nil, place.map({ tracks[$0] == track }) ?? true {
            resume()
            return
        }
        unload()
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

    func play(at rate: Double) {
        speed = rate
        UserDefaults.standard.set(rate, forKey: "podcastSpeed")
        guard track?.spot != nil, let player else { return }
        player.defaultRate = Float(rate)
        if playing { player.rate = Float(rate) }
        publish()
    }

    private func tell(finished: Bool = false) {
        guard let held = hearing, let connection else { return }
        hearing = nil
        guard held.counts(length: duration) else { return }
        let play = held.play(length: duration, finished: finished)
        Task { await Plays.shared.keep(play, connection: connection) }
    }

    private func hear(_ chosen: Track, at moment: Double) {
        tell()
        hearing = chosen.song == nil && chosen.spot == nil ? nil
            : Hearing(trackId: chosen.song, episodeId: chosen.spot?.episode, at: moment)
    }

    private func remember(finished: Bool = false) {
        guard let spot = track?.spot, let connection else { return }
        let episode = spot.episode
        let reached = finished ? 0 : time
        guard finished || (reached >= 1 && reached != places.last(episode)) else { return }
        places.keep(episode, at: reached, finished: finished, told: spot.place, done: spot.finished)
        Task {
            await Shelf.shared.keep(.init(episodeId: episode, seconds: reached, finished: finished), connection: connection)
            kept += 1
        }
    }

    private func reached(_ spot: Spot) -> Double {
        places.start(spot.episode, told: spot.place, done: spot.finished)
    }

    private func passed() {
        hearing?.moved(to: time)
        guard let spot = track?.spot, !loading else { return }
        if abs(time - reached(spot)) >= Self.keepEvery { remember() }
    }

    private static func dropped(_ error: (any Error)?) -> Bool {
        guard let error = error as NSError? else { return false }
        return error.domain == NSURLErrorDomain || (error.userInfo[NSUnderlyingErrorKey] as? NSError)?.domain == NSURLErrorDomain
    }

    private func start(_ place: Int, from asked: Double = 0, again: Bool = false) async {
        guard queue.indices.contains(place), let connection else { return }
        tell()
        unload()
        lined.move(to: place)
        let mine = turn
        let chosen = queue[place]
        let resumed = asked > 0 ? asked : wanted ?? chosen.spot.map(reached) ?? 0
        wanted = nil
        let media = chosen.media
        hear(chosen, at: resumed)
        track = chosen
        loading = true
        prepareCommands()
        publish()
        dress(chosen)
        learn(chosen)

        if speaker != nil {
            time = resumed
            await castFrom(place, at: resumed)
            return
        }

        do {
            let asset: AVURLAsset
            opening = nil
            if let file = chosen.spot.flatMap({ Shelf.shared.file($0.episode) }) {
                asset = AVURLAsset(url: file)
            } else {
                let opened = try await connection.opening(for: "GET", media.contentUrl)
                asset = AVURLAsset(url: connection.url(at: media.contentUrl),
                                   options: ["AVURLAssetHTTPHeaderFieldsKey": ["Authorization": opened.authorization]])
                guard turn == mine else { return }
                opening = opened
            }
            guard turn == mine else { return }
            listening()
            let item = AVPlayerItem(asset: asset)
            let made = AVPlayer(playerItem: item)
            player = made
            if chosen.spot != nil {
                made.defaultRate = Float(speed)
                item.audioTimePitchAlgorithm = .timeDomain
            }
            watch(made, item: item)
            watchSkips()
            if resumed == 0 { made.play() }

            while item.status == .unknown {
                try? await Task.sleep(for: .milliseconds(150))
                if player !== made { return }
            }
            loading = false
            if item.status == .failed {
                if !again, Self.dropped(item.error) {
                    await start(place, from: resumed, again: true)
                    return
                }
                if let error = item.error { Reports.shared.caught(error, doing: "Playback", screen: "/player") }
                failure = item.error?.localizedDescription ?? "xixo did not hand over the file."
                playing = false
                return
            }
            let known = (try? await item.asset.load(.duration).seconds) ?? 0
            guard player === made else { return }
            if known.isFinite, known > 0 { duration = known }
            if resumed > 0 {
                seek(to: resumed)
                made.play()
            }
            publish()
        } catch {
            guard turn == mine else { return }
            loading = false
            failure = error.localizedDescription
        }
    }

    private func learn(_ chosen: Track) {
        guard let spot = chosen.spot, let connection else { return }
        let source = Shelf.shared.source(spot.episode) ?? chosen.media.contentUrl
        detail = Shelf.shared.detail(spot.episode)?.timed(for: source)
        learning = Task { [weak self] in
            let found = try? await connection.run(Operations.episodeDetail, .init(id: spot.episode)).episode
            guard !Task.isCancelled, let self else { return }
            if let found { self.detail = found.timed(for: source) }
            self.setSkips()
        }
    }

    func skipAds(_ on: Bool) {
        skipsAds = on
        UserDefaults.standard.set(on, forKey: "podcastSkipsAds")
        setSkips()
    }

    func skipSilence(_ on: Bool) {
        skipsSilence = on
        UserDefaults.standard.set(on, forKey: "podcastSkipsSilence")
        setSkips()
    }

    func playSkipped() {
        guard let skipped else { return }
        skips.spare(skipped)
        self.skipped = nil
        seek(to: skipped.from)
    }

    private func setSkips() {
        skips = Skips(detail, ads: skipsAds, silences: skipsSilence && cast == nil)
        watchSkips()
    }

    private func watchSkips() {
        unwatchSkips()
        let times = skips.starts.map { NSValue(time: CMTime(seconds: $0 + 0.02, preferredTimescale: 600)) }
        guard let player, !times.isEmpty else { return }
        skipObserver = player.addBoundaryTimeObserver(forTimes: times, queue: .main) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.loading, let now = self.player?.currentTime().seconds else { return }
                self.skip(reaching: now)
            }
        }
    }

    private func unwatchSkips() {
        if let skipObserver { player?.removeTimeObserver(skipObserver) }
        skipObserver = nil
    }

    private func skip(reaching now: Double) {
        guard playing, let jump = skips.jump(reaching: now) else { return }
        seek(to: duration > 0 ? min(jump.to, duration - 1) : jump.to)
        guard jump.kind == .ad else { return }
        skipped = jump
        skipNote?.cancel()
        skipNote = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { self?.skipped = nil }
        }
    }

    func nap(_ chosen: Sleep?) {
        sleeping?.cancel()
        sleep = chosen
        guard case .at(let moment) = chosen else { return }
        sleeping = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, moment.timeIntervalSinceNow)))
            guard !Task.isCancelled, let self else { return }
            self.sleep = nil
            self.pause()
        }
    }

    private func follow() {
        guard sleep != .episodeEnd else {
            sleep = nil
            return
        }
        guard let connection, let done = track?.spot?.episode else { return }
        #if os(iOS)
        let held = UIApplication.shared.beginBackgroundTask()
        #endif
        following = Task { [weak self] in
            let next = await Shelf.shared.next(after: done, connection: connection)
            if !Task.isCancelled, let self, self.track?.spot?.episode == done, !self.playing, let next, let show = next.podcast {
                self.following = nil
                await self.play(next, of: show, connection: connection)
            }
            #if os(iOS)
            UIApplication.shared.endBackgroundTask(held)
            #endif
        }
    }

    private func dress(_ chosen: Track) {
        art?.cancel()
        artwork = nil
        tone = nil
        guard let thumbnail = chosen.thumbnail, let connection else { return }
        art = Task { [weak self] in
            guard let found = try? await Images.shared.data(at: thumbnail, from: connection), !Task.isCancelled else { return }
            self?.artwork = found
            self?.publish()
            let tone = await Task.detached { Tone(found) }.value
            if !Task.isCancelled { self?.tone = tone }
        }
    }

    func toggle() {
        playing ? pause() : resume()
    }

    func pause() {
        if let cast {
            Task { await cast.pause() }
            return
        }
        player?.pause()
    }

    func resume() {
        if let cast, failure == nil, !castDone, !castPlaces.isEmpty {
            Task { await cast.play() }
            return
        }
        guard let player, failure == nil else {
            let place = index, reached = time
            if track != nil { Task { await start(place, from: reached) } }
            return
        }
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
        if let cast {
            time = seconds
            castMark = (seconds, Date())
            Task { await cast.seek(to: seconds) }
            return
        }
        guard let player else { return }
        time = seconds
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in self?.publish() }
        }
    }

    private func unload() {
        if !loading { remember() }
        turn += 1
        player?.pause()
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        unwatchSkips()
        learning?.cancel()
        following?.cancel()
        detail = nil
        skips = Skips()
        skipped = nil
        timeObserver = nil
        statusObserver = nil
        itemObserver = nil
        art?.cancel()
        art = nil
        castClock?.cancel()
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
        tell()
        leaveSpeaker()
        unload()
        nap(nil)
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
                guard !self.loading else { return }
                self.time = now.seconds.isFinite ? now.seconds : 0
                self.passed()
            }
        }
        statusObserver = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let now = player.timeControlStatus != .paused
            let waiting = player.timeControlStatus == .waitingToPlayAtSpecifiedRate
            Task { @MainActor in
                guard let self, self.player === player else { return }
                self.playing = now
                if !now, !self.loading, self.duration == 0 || self.time < self.duration - 1 { self.remember() }
                self.publish()
                if waiting, !self.loading, self.opening?.ended == true { self.recover(item) }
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
        tell(finished: true)
        if track?.spot != nil {
            remember(finished: true)
            playing = false
            player?.seek(to: .zero)
            time = 0
            publish()
            follow()
            return
        }
        if lined.repeats == .one {
            if let track { hear(track, at: 0) }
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
            MPNowPlayingInfoPropertyPlaybackRate: playing ? (track.spot != nil && cast == nil ? speed : 1.0) : 0.0,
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

    private var castRepeat: CastRepeat {
        if track?.spot != nil { return .off }
        return switch lined.repeats {
        case .off: .off
        case .all: .all
        case .one: .one
        }
    }

    func cast(to device: CastDevice) {
        guard device != speaker else { return }
        let reached = time, place = index
        leaveSpeaker()
        unload()
        time = reached
        speaker = device
        loading = track != nil
        castResume = (place, reached)
        join(device)
    }

    func playHere() {
        guard speaker != nil else { return }
        let reached = time, wasPlaying = playing, place = index
        leaveSpeaker()
        settle(place, at: reached)
        if wasPlaying { Task { await start(place, from: reached) } }
    }

    func turn(volume level: Double) {
        volume = level
        if let cast { Task { await cast.volume(level) } }
    }

    func away() {
        if cast != nil { castAway = true }
    }

    func returned() {
        guard castAway, let speaker, let castSession else { return }
        castAway = false
        join(speaker, again: castSession)
    }

    private func join(_ device: CastDevice, again: String? = nil) {
        castEvents?.cancel()
        if let old = cast { Task { await old.close() } }
        let made = device.session(rejoining: again)
        cast = made
        castEvents = Task { [weak self] in
            await made.open()
            for await event in made.events {
                guard !Task.isCancelled, let self, self.cast === made else { return }
                self.heard(event)
            }
        }
    }

    private func heard(_ event: CastEvent) {
        switch event {
        case .ready(let session):
            castSession = session
            guard let resumed = castResume else { return }
            castResume = nil
            if track != nil { Task { await start(resumed.place, from: resumed.time) } }
        case .volume(let level):
            volume = level
        case .refused(let why):
            loading = false
            playing = false
            failure = why
        case .status(let status):
            heard(status)
        case .closed:
            if castAway { return }
            let name = speaker?.name ?? "the speaker"
            let place = index, reached = time
            let never = castSession == nil
            if let castSession, !castTried, let speaker {
                castTried = true
                join(speaker, again: castSession)
                return
            }
            leaveSpeaker()
            settle(place, at: reached)
            if never { failure = "xixo could not connect to \(name)." }
        }
    }

    private func heard(_ status: CastStatus) {
        castTried = false
        guard let url = status.url, let place = castPlaces[url], queue.indices.contains(place) else { return }
        if place != index {
            lined.move(to: place)
            hear(queue[place], at: 0)
            track = queue[place]
            duration = 0
            dress(queue[place])
        }
        loading = status.state == .buffering || status.state == .loading
        playing = status.state == .playing || loading
        if let known = status.duration, known > 0 { duration = known }
        if status.state == .idle {
            if status.idleReason == "ERROR" { failure = "\(speaker?.name ?? "The speaker") could not play this." }
            if status.idleReason == "FINISHED" {
                tell(finished: true)
                castDone = true
                remember(finished: true)
                time = 0
                if track?.spot != nil { follow() }
            }
            if status.idleReason == SonosSession.stopped {
                castDone = true
                remember()
            }
        } else {
            castDone = false
            failure = nil
            time = status.time
            castMark = (status.time, Date())
        }
        tick()
        publish()
    }

    private func tick() {
        castClock?.cancel()
        guard playing, !loading else { return }
        castClock = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled, let self else { return }
                let now = self.castMark.time + Date().timeIntervalSince(self.castMark.at)
                self.time = self.duration > 0 ? min(now, self.duration) : now
                self.skip(reaching: self.time)
                self.passed()
            }
        }
    }

    private func recast() {
        let place = index, reached = time
        Task { await castFrom(place, at: reached) }
    }

    private func castFrom(_ place: Int, at reached: Double) async {
        guard let cast, castSession != nil, let connection else { return }
        let mine = turn
        castWhole = lined.repeats == .all
        let places = Array((Array(place..<queue.count) + (castWhole ? Array(0..<place) : [])).prefix(Self.castMost))
        let wanted = places.map { (place: $0, track: queue[$0]) }

        do {
            let paths = Array(Set(wanted.flatMap { [$0.track.media.contentUrl, $0.track.thumbnail].compactMap { $0 } }))
            let made = try await connection.run(Operations.castLinks, .init(paths: paths)).castLinks
            guard turn == mine, self.cast === cast else { return }

            let links = Dictionary(made.map { ($0.path, $0) }) { first, _ in first }
            guard let chosen = wanted.first, links[chosen.track.media.contentUrl] != nil else {
                loading = false
                failure = "xixo could not make a link to play this."
                return
            }
            var found: [String: Int] = [:]
            let songs = wanted.compactMap { wanted -> CastSong? in
                guard let link = links[wanted.track.media.contentUrl] else { return nil }
                let url = connection.url(at: link.url)
                found[url.absoluteString] = wanted.place
                return CastSong(url: url, contentType: link.contentType, title: wanted.track.title, artist: wanted.track.artist,
                                album: wanted.track.album, cover: wanted.track.thumbnail.flatMap { links[$0] }.map { connection.url(at: $0.url) })
            }
            castPlaces = found
            await cast.load(songs, from: reached, repeating: castRepeat)
        } catch {
            guard turn == mine else { return }
            loading = false
            failure = error.localizedDescription
        }
    }

    private func settle(_ place: Int, at reached: Double) {
        let known = duration
        turn += 1
        lined.move(to: place)
        loading = false
        playing = false
        time = reached
        duration = known
        publish()
    }

    private func leaveSpeaker() {
        castEvents?.cancel()
        castEvents = nil
        castClock?.cancel()
        castClock = nil
        if let old = cast { Task { await old.leave() } }
        cast = nil
        speaker = nil
        castSession = nil
        castPlaces = [:]
        castAway = false
        castTried = false
        castDone = false
        castResume = nil
    }
}
