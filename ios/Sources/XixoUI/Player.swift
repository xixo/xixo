import AVKit
import SwiftUI
import XixoKit

struct Player: View {
    let media: Media
    let connection: Connection

    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if let player {
                    VideoPlayer(player: player) {
                        if media.contentType.hasPrefix("audio/") {
                            Image(systemName: "waveform")
                                .font(.system(size: 96, weight: .light))
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    }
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
            }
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
            player?.pause()
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            #endif
        }
    }

    private func start() async {
        do {
            let token = try await connection.bearer()
            #if os(iOS)
            let audio = AVAudioSession.sharedInstance()
            try? audio.setCategory(.playback, mode: media.contentType.hasPrefix("video/") ? .moviePlayback : .default)
            try? audio.setActive(true)
            #endif
            let asset = AVURLAsset(url: connection.url(at: media.contentUrl),
                                   options: ["AVURLAssetHTTPHeaderFieldsKey": ["Authorization": "Bearer \(token)"]])
            let item = AVPlayerItem(asset: asset)
            let made = AVPlayer(playerItem: item)
            player = made
            made.play()
            while item.status == .unknown {
                try? await Task.sleep(for: .milliseconds(250))
                if Task.isCancelled { return }
            }
            if item.status == .failed {
                player = nil
                failure = item.error?.localizedDescription ?? "xixo did not hand over the file."
            }
        } catch {
            failure = error.localizedDescription
        }
    }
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
