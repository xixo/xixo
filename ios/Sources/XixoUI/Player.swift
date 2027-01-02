import AVKit
import SwiftUI
import XixoKit

struct Player: View {
    let media: Media
    var title: String?
    var feed: String?
    var from: Double?
    let connection: Connection

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var player: AVPlayer?
    @State private var failure: String?
    @State private var casting: VideoCast?
    @State private var choosing = false
    @State private var sizes: [VideoSize] = []
    @State private var size = VideoSize.auto
    @State private var touched: Date? = Date()
    @State private var speed: Float = 1
    @State private var filling = false
    @State private var kept: Operations.WatchVariables?
    @State private var tapped: (side: Int, at: Date)?
    @State private var skipped: (seconds: Int, at: Date)?
    @State private var waitingToToggle: Task<Void, Never>?
    #if os(iOS)
    @State private var floating = Floating()
    #endif

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if player != nil || casting != nil {
                TimelineView(.periodic(from: .now, by: 0.5)) { moment in
                    screen(at: moment.date)
                }
            } else {
                if let failure {
                    ContentUnavailableView {
                        Label("Could not play this", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(failure)
                    }
                } else {
                    ProgressView().tint(.white)
                }
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .background(.white.opacity(0.15), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        #if os(iOS)
        .sheet(isPresented: $choosing) {
            ScreensView(showing: casting?.device, airPlaying: casting == nil && player?.isExternalPlaybackActive == true) { device in
                show(on: device)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { casting?.returned() } else if phase == .background { casting?.left() }
        }
        .persistentSystemOverlays(.hidden)
        #else
        .frame(minWidth: 640, minHeight: 400)
        #endif
        .onChange(of: size) { recast() }
        .onChange(of: speed) {
            player?.defaultRate = speed
            if player?.timeControlStatus != .paused { player?.rate = speed }
        }
        .preferredColorScheme(.dark)
        .task { await start() }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                await keep()
            }
        }
        .onDisappear {
            let last = place()
            Task { await keep(last) }
            if let casting { Task { _ = await casting.stop() } }
            player?.pause()
            #if os(iOS)
            if Music.shared.track == nil {
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
            #endif
        }
    }

    private var shownTitle: String { title ?? Title.withoutEnding(media.filename) }

    private func screen(at moment: Date) -> some View {
        let state = reading()
        let visible = state.screen != nil || !state.playing || touched.map { moment.timeIntervalSince($0) < 4 } == true
        let skip = skipped.flatMap { Date().timeIntervalSince($0.at) < 0.8 ? $0.seconds : nil }

        return ZStack {
            if let player, state.screen == nil {
                #if os(iOS)
                VideoSurface(player: player, filling: filling, floating: floating).ignoresSafeArea()
                #else
                VideoSurface(player: player)
                #endif
            } else {
                Placard(state: state)
            }

            GeometryReader { space in
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { tap(at: $0.location.x, of: space.size.width, visible: visible, state: state) })
                    .simultaneousGesture(MagnifyGesture().onEnded { pinch in withAnimation(.spring(duration: 0.3)) { filling = pinch.magnification > 1 } })
                    .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { drag in
                        if drag.translation.height > 120, abs(drag.translation.width) < 90 { dismiss() }
                    })
            }
            .accessibilityHidden(true)

            PlayerControls(title: shownTitle, state: state, sizes: sizes, size: $size, speed: $speed, floats: floats,
                           touch: { touched = Date() }, toggle: toggle, seek: seek, float: float, close: { dismiss() }, choose: { choosing = true })
                .opacity(visible ? 1 : 0)
                .allowsHitTesting(visible)
                .animation(.easeInOut(duration: 0.25), value: visible)

            if let skip {
                Skipped(seconds: skip)
                    .frame(maxWidth: .infinity, alignment: skip < 0 ? .leading : .trailing)
                    .padding(.horizontal, 28)
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeOut(duration: 0.2), value: skip)
        .sensoryFeedback(.impact(weight: .light), trigger: skipped?.seconds)
        #if os(iOS)
        .statusBarHidden(!visible)
        #endif
    }

    private var floats: Bool {
        #if os(iOS)
        Floating.possible
        #else
        false
        #endif
    }

    private func float() {
        #if os(iOS)
        floating.toggle()
        #endif
    }

    private func tap(at x: Double, of width: Double, visible: Bool, state: PlayerState) {
        let side = x < width * 0.35 ? -1 : (x > width * 0.65 ? 1 : 0)
        let now = Date()

        if side != 0, let last = tapped, last.side == side, now.timeIntervalSince(last.at) < 0.35 {
            waitingToToggle?.cancel()
            let before = skipped.flatMap { $0.seconds.signum() == side && now.timeIntervalSince($0.at) < 0.8 ? $0.seconds : nil } ?? 0
            let wanted = state.time + Double(side * 10)
            skipped = (before + side * 10, now)
            tapped = (side, now)
            seek(to: state.duration > 0 ? min(max(wanted, 0), state.duration) : max(wanted, 0))
            Task {
                try? await Task.sleep(for: .milliseconds(850))
                if let shown = skipped, Date().timeIntervalSince(shown.at) >= 0.8 { skipped = nil }
            }
            return
        }

        tapped = (side, now)
        waitingToToggle?.cancel()
        waitingToToggle = Task {
            if side != 0 { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            touched = visible ? nil : Date()
        }
    }

    private func reading() -> PlayerState {
        if let casting {
            return PlayerState(time: casting.time, duration: casting.duration, playing: casting.state == .playing,
                               waiting: casting.state == .loading || casting.state == .buffering, screen: casting.device.name,
                               finished: casting.finished, failure: casting.failure)
        }
        guard let player, let item = player.currentItem else { return PlayerState(waiting: true) }

        let length = item.duration.seconds
        let tall = Int(item.presentationSize.height)
        let loaded = item.loadedTimeRanges.map { $0.timeRangeValue.end.seconds }.filter(\.isFinite).max() ?? 0

        return PlayerState(time: player.currentTime().seconds, duration: length.isFinite ? length : 0, buffered: loaded,
                           playing: player.timeControlStatus != .paused,
                           waiting: player.timeControlStatus == .waitingToPlayAtSpecifiedRate || item.status == .unknown,
                           screen: player.isExternalPlaybackActive ? Self.route : nil, lines: tall > 0 ? tall : nil)
    }

    private static var route: String {
        #if os(iOS)
        AVAudioSession.sharedInstance().currentRoute.outputs.first?.portName ?? "AirPlay"
        #else
        "AirPlay"
        #endif
    }

    private func place() -> Operations.WatchVariables? {
        guard let feed else { return nil }
        let state = reading()
        guard state.time.isFinite, state.time >= 1 || state.finished else { return nil }

        return .init(feedId: feed, seconds: state.time, length: state.duration > 0 ? state.duration : nil, finished: state.finished)
    }

    private func keep(_ held: Operations.WatchVariables? = nil) async {
        guard let held = held ?? place(), held != kept else { return }

        kept = held
        _ = try? await connection.run(Operations.keepWatch, held)
    }

    #if os(iOS)
    private static func described(_ title: String, art: Data?) -> [AVMetadataItem] {
        let named = AVMutableMetadataItem()
        named.identifier = .commonIdentifierTitle
        named.value = title as NSString
        named.extendedLanguageTag = "und"
        guard let art else { return [named] }

        let shown = AVMutableMetadataItem()
        shown.identifier = .commonIdentifierArtwork
        shown.value = art as NSData
        shown.dataType = kCMMetadataBaseDataType_JPEG as String
        shown.extendedLanguageTag = "und"

        return [named, shown]
    }
    #endif

    private func toggle() {
        if let casting {
            casting.toggle()
        } else if player?.timeControlStatus == .paused {
            player?.play()
        } else {
            player?.pause()
        }
    }

    private func seek(to wanted: Double) {
        if let casting {
            casting.seek(to: wanted)
        } else {
            player?.seek(to: CMTime(seconds: wanted, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        }
    }

    private func recast() {
        guard let old = casting else { return }

        Task {
            let reached = await old.stop()
            guard casting === old else { return }
            casting = VideoCast(media, title: media.filename, on: old.device, from: reached, connection: connection, size: size)
        }
    }

    private func show(on device: CastDevice?) {
        guard device?.id != casting?.device.id else { return }
        let old = casting
        let reached = old?.time ?? player?.currentTime().seconds ?? 0
        player?.pause()

        Task {
            let left = await old?.stop()
            let from = left ?? (reached.isFinite ? reached : 0)

            if let device {
                casting = VideoCast(media, title: media.filename, on: device, from: from, connection: connection, size: size)
            } else {
                casting = nil
                await player?.seek(to: CMTime(seconds: from, preferredTimescale: 600))
                player?.play()
            }
        }
    }

    private func start() async {
        let made = AVPlayer()
        var reached = CMTime.zero
        var playing = true
        var began = Date.distantPast
        var outside = false

        #if os(iOS)
        let audio = AVAudioSession.sharedInstance()
        try? audio.setCategory(.playback, mode: .moviePlayback)
        try? audio.setActive(true)
        #endif

        var stream: String?

        #if os(iOS)
        var art: Data?
        if let cover = media.thumbnailUrl { art = try? await Images.shared.data(at: cover, from: connection) }
        let described = Self.described(shownTitle, art: art)
        #endif

        if let from {
            reached = CMTime(seconds: from, preferredTimescale: 600)
        } else if let feed, let left = try? await connection.run(Operations.watches, .init(feedIds: [feed])).watches.first, left.started {
            reached = CMTime(seconds: left.seconds, preferredTimescale: 600)
        }

        if let parts = media.streamPath {
            do {
                let listed = try await connection.data(at: parts, within: Self.indexed)
                stream = parts
                sizes = VideoSize.offered(in: String(decoding: listed, as: UTF8.self))
            } catch XixoError.unexpectedStatus(let status, let said) where media.playsOnlyInParts && Media.refused(status, said) {
                failure = said
                return
            } catch {
                guard !error.isCancellation else { return }
            }
        }

        do {
            while !Task.isCancelled {
                let opened = size
                let path = stream.map(opened.path) ?? media.contentUrl
                let opening = outside ? try await connection.castable(media.contentUrl, at: opened) : try await connection.playable(path)
                let item = AVPlayerItem(asset: AVURLAsset(url: opening.url, options: opening.options))
                #if os(iOS)
                item.externalMetadata = described
                #endif
                guard !Task.isCancelled else { return }
                let handedOver = { made.isExternalPlaybackActive && !opening.headers.isEmpty }
                made.replaceCurrentItem(with: item)
                player = made
                began = Date()

                while item.status == .unknown, !handedOver(), size == opened, Date().timeIntervalSince(began) < Self.opened {
                    try await Task.sleep(for: .milliseconds(250))
                }
                if item.status == .readyToPlay {
                    if reached > .zero { _ = await made.seek(to: reached) }
                    if playing { made.play() }
                }

                while item.status == .readyToPlay, !handedOver(), size == opened {
                    reached = made.currentTime()
                    playing = made.timeControlStatus != .paused
                    if made.timeControlStatus == .waitingToPlayAtSpecifiedRate, opening.ended { break }
                    try await Task.sleep(for: .milliseconds(250))
                }

                if handedOver() {
                    outside = true
                    continue
                }
                if size != opened { continue }
                if item.status == .readyToPlay || (reached > .zero && Date().timeIntervalSince(began) > Self.settled) { continue }
                player = nil
                if let error = item.error {
                    Reports.shared.caught(error, doing: "Playback", screen: "/item")
                } else {
                    Reports.shared.add(AppReport(errorClass: "PlaybackStalled",
                                                 message: "Playback: a \(media.contentType) file did not open in \(Int(Self.opened)) seconds",
                                                 screen: "/item"))
                }
                made.replaceCurrentItem(with: nil)
                failure = item.error?.localizedDescription ?? "xixo did not hand over the file."
                return
            }
        } catch {
            guard !error.isCancellation else { return }
            player = nil
            failure = error.localizedDescription
        }
    }

    private static let settled: TimeInterval = 30
    private static let opened: TimeInterval = 60
    private static let indexed: TimeInterval = 120
}

extension View {
    func player(_ playing: Binding<Media?>, titled title: String? = nil, feed: String? = nil, from: Double? = nil, connection: Connection) -> some View {
        #if os(iOS)
        fullScreenCover(item: playing) { media in
            Player(media: media, title: title, feed: feed, from: from, connection: connection)
        }
        #else
        sheet(item: playing) { media in
            Player(media: media, title: title, feed: feed, from: from, connection: connection)
        }
        #endif
    }
}
