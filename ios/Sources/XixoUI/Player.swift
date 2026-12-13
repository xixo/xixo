import AVKit
import SwiftUI
import XixoKit

struct Player: View {
    let reference: Reference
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
                        if reference.contentType.hasPrefix("audio/") {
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
            .navigationTitle(reference.filename)
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .darkBars()
            .overlay(alignment: .topLeading) {
                if player == nil {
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
        .onDisappear { player?.pause() }
    }

    private func start() async {
        do {
            let token = try await connection.bearer()
            let asset = AVURLAsset(url: connection.url(at: reference.contentUrl),
                                   options: ["AVURLAssetHTTPHeaderFieldsKey": ["Authorization": "Bearer \(token)"]])
            let item = AVPlayerItem(asset: asset)
            let made = AVPlayer(playerItem: item)
            player = made
            made.play()
            let began = Date.now
            while item.status == .unknown, Date.now.timeIntervalSince(began) < 120 {
                try? await Task.sleep(for: .milliseconds(250))
            }
            Trace.log("player \(reference.filename) status=\(item.status.rawValue) after \(Date.now.timeIntervalSince(began))s error=\(item.error?.localizedDescription ?? "")")
        } catch {
            failure = error.localizedDescription
        }
    }
}

extension Reference {
    var plays: Bool {
        contentType.hasPrefix("video/") || contentType.hasPrefix("audio/")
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

    func player(_ playing: Binding<Reference?>, connection: Connection) -> some View {
        #if os(iOS)
        fullScreenCover(item: playing) { reference in
            Player(reference: reference, connection: connection)
        }
        #else
        sheet(item: playing) { reference in
            Player(reference: reference, connection: connection)
        }
        #endif
    }
}
