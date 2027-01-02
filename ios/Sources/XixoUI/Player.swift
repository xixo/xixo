import AVKit
import SwiftUI
import XixoKit

struct Player: View {
    let media: Media
    let connection: Connection

    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var failure: String?
    @State private var casting: VideoCast?
    @State private var choosing = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if let casting {
                    CastingView(cast: casting)
                } else if let player {
                    VideoPlayer(player: player)
                        .ignoresSafeArea()
                } else if let failure {
                    ContentUnavailableView {
                        Label("Could not play this", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(failure)
                    }
                } else {
                    ProgressView()
                        .tint(.white)
                }
            }
            .navigationTitle(media.filename)
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                #if os(iOS)
                if player != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button { choosing = true } label: {
                            Image(systemName: casting == nil ? "tv" : "tv.fill")
                        }
                        .accessibilityLabel(casting.map { "Playing on \($0.device.name)" } ?? "Play on a TV")
                    }
                }
                #endif
            }
            #if os(iOS)
            .sheet(isPresented: $choosing) {
                ScreensView(showing: casting?.device) { device in show(on: device) }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { casting?.returned() } else if phase == .background { casting?.left() }
            }
            #endif
            .darkBars()
            .overlay(alignment: .topLeading) {
                if player == nil, failure == nil {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(.black.opacity(0.45), in: Circle())
                    }
                    .accessibilityLabel("Close")
                    .padding(16)
                }
            }
        }
        .preferredColorScheme(.dark)
        .task { await start() }
        .onDisappear {
            if let casting { Task { _ = await casting.stop() } }
            player?.pause()
            #if os(iOS)
            if Music.shared.track == nil {
                try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            }
            #endif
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
                casting = VideoCast(media, title: media.filename, on: device, from: from, connection: connection)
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

        var path = media.contentUrl

        if let parts = media.streamPath {
            do {
                _ = try await connection.data(at: parts, within: Self.indexed)
                path = parts
            } catch XixoError.unexpectedStatus(let status, let said) where Media.refused(status, said) {
                failure = said
                return
            } catch {
                guard !error.isCancellation else { return }
            }
        }

        do {
            while !Task.isCancelled {
                let opening = outside ? try await connection.castable(media.contentUrl) : try await connection.playable(path)
                let item = AVPlayerItem(asset: AVURLAsset(url: opening.url, options: opening.options))
                guard !Task.isCancelled else { return }
                let handedOver = { made.isExternalPlaybackActive && !opening.headers.isEmpty }
                made.replaceCurrentItem(with: item)
                player = made
                began = Date()

                while item.status == .unknown, !handedOver(), Date().timeIntervalSince(began) < Self.opened {
                    try await Task.sleep(for: .milliseconds(250))
                }
                if item.status == .readyToPlay {
                    if reached > .zero { _ = await made.seek(to: reached) }
                    if playing { made.play() }
                }

                while item.status == .readyToPlay, !handedOver() {
                    reached = made.currentTime()
                    playing = made.timeControlStatus != .paused
                    if made.timeControlStatus == .waitingToPlayAtSpecifiedRate, opening.ended { break }
                    try await Task.sleep(for: .milliseconds(250))
                }

                if handedOver() {
                    outside = true
                    continue
                }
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
    func darkBars() -> some View {
        #if os(iOS)
        toolbarColorScheme(.dark, for: .navigationBar)
        #else
        self
        #endif
    }

    func player(_ playing: Binding<Media?>, connection: Connection) -> some View {
        #if os(iOS)
        fullScreenCover(item: playing) { media in
            Player(media: media, connection: connection)
        }
        #else
        sheet(item: playing) { media in
            Player(media: media, connection: connection)
        }
        #endif
    }
}
