import AVFoundation
import SwiftUI
import XixoKit

struct RecordingView: View {
    let id: String
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var feed: Feed?
    @State private var recording = Recording()
    @State private var unheard: String?
    @State private var failure: String?
    @State private var playback = Playback()
    @State private var renaming = false
    @State private var draft = ""

    var body: some View {
        Group {
            if let feed {
                loaded(feed)
            } else if let failure {
                ContentUnavailableView {
                    Label("Could not open this recording", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(failure)
                } actions: {
                    Button("Try again") { Task { await load() } }
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle("")
        .inlineTitle()
        .toolbar {
            if let feed {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        NavigationLink(value: feed.id) {
                            Label("Open in xixo", systemImage: "square.grid.2x2")
                        }
                        Button { draft = feed.shown; renaming = true } label: {
                            Label("Rename", systemImage: "character.cursor.ibeam")
                        }
                        ShareLink(item: connection.origin.appending(path: "items/\(feed.id)"))
                    } label: {
                        Label("More", systemImage: "ellipsis.circle")
                    }
                }
            }
        }
        .sheet(isPresented: $renaming) {
            Editor(title: "Rename", text: $draft, multiline: false) {
                renaming = false
                Task {
                    _ = try? await connection.run(Operations.rename, .init(id: id, title: draft))
                    await load()
                }
            } cancel: { renaming = false }
        }
        .task(id: id) { await load() }
        .onDisappear { playback.stop() }
    }

    private func loaded(_ feed: Feed) -> some View {
        let lines = recording.lines

        return ScrollViewReader { proxy in
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(feed.shown)
                            .font(.title2.weight(.semibold))
                        Text(about(feed, recording))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 4, trailing: 16))
                }

                Section {
                    controls(recording)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 12, trailing: 16))
                }

                if !lines.isEmpty {
                    Section {
                        ForEach(lines) { line in
                            Button { playback.seek(to: line.at) } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(line.stamp)
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                        .frame(minWidth: 40, alignment: .trailing)
                                    Text(line.text)
                                        .font(.body)
                                        .fontWeight(current == line.id ? .semibold : .regular)
                                        .foregroundStyle(current == nil || current == line.id ? .primary : .secondary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .buttonStyle(.plain)
                            .id(line.id)
                            .listRowSeparator(.hidden)
                        }
                    } header: {
                        Text("Transcript")
                    } footer: {
                        if let locale = spokenIn(feed) { Text(locale) }
                    }
                } else {
                    Section("Transcript") {
                        Text(unheard ?? (feed.analyzedAt == nil ? "The words are written down once the recording is analyzed."
                                                                : "No words were heard in this recording."))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.plain)
            .onChange(of: current) { _, line in
                guard let line, playback.playing else { return }
                withAnimation { proxy.scrollTo(line, anchor: .center) }
            }
            .task(id: feed.id) {
                guard let media = feed.media else { return }
                await playback.load(media, connection: connection, length: recording.duration)
            }
        }
    }

    private var current: Transcript.Line.ID? {
        Transcript.current(in: recording.lines, at: playback.time)
    }

    private func controls(_ recording: Recording) -> some View {
        VStack(spacing: 12) {
            Slider(value: Binding(get: { playback.time }, set: { playback.scrub(to: $0) }),
                   in: 0...max(playback.duration, 1), onEditingChanged: { playback.scrubbing($0) })
                .disabled(!playback.ready)

            HStack {
                Text(Recording.length(playback.time))
                Spacer()
                Text("-" + Recording.length(max(playback.duration - playback.time, 0)))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)

            HStack(spacing: 44) {
                Button { playback.skip(by: -15) } label: {
                    Image(systemName: "gobackward.15").font(.title2)
                }
                Button { playback.toggle() } label: {
                    Image(systemName: playback.playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 40))
                        .frame(width: 64, height: 64)
                }
                Button { playback.skip(by: 15) } label: {
                    Image(systemName: "goforward.15").font(.title2)
                }
            }
            .buttonStyle(.plain)
            .disabled(!playback.ready)
            .accessibilityElement(children: .contain)

            if let failure = playback.failure {
                Text(failure)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    private func about(_ feed: Feed, _ recording: Recording) -> String {
        var parts: [String] = []
        let moment = recording.recordedAt ?? feed.createdAt
        parts.append(moment.formatted(date: .abbreviated, time: .shortened))
        if let duration = recording.duration, duration > 0 { parts.append(Recording.length(duration)) }
        if let folder = recording.folder, !folder.isEmpty { parts.append("Voice Memos · \(folder)") } else if recording.memo { parts.append("Voice memo") }
        if recording.deleted { parts.append("In Recently Deleted") }
        return parts.joined(separator: " · ")
    }

    private func spokenIn(_ feed: Feed) -> String? {
        feed.details.first { $0.step == "memo" && $0.label.lowercased() == "folder" }.map { _ in "Transcribed by the Voice Memos app." }
    }

    private func load() async {
        failure = nil

        do {
            guard let found = try await connection.run(Operations.feed, .init(id: id)).feed else {
                failure = "xixo doesn't have this recording, or your account can't open it."
                return
            }
            feed = found
        } catch where error.isCancellation {
            return
        } catch {
            failure = store.failed(error)
            return
        }

        do {
            recording = try await connection.run(Operations.recording, .init(id: id)).feed?.recording ?? Recording()
            unheard = nil
        } catch where error.isCancellation {
        } catch {
            guard let said = store.failed(error) else { return }
            unheard = Older.said(said) ?? "The transcript did not load: \(said)"
        }
    }
}

enum Older {
    static func said(_ failure: String) -> String? {
        guard failure.contains("'recording'"), failure.contains("exist") else { return nil }

        return "Your xixo is older than this app. Update xixo to 0.17 or newer for recordings."
    }
}

@MainActor
@Observable
final class Playback {
    private(set) var time = 0.0
    private(set) var duration = 0.0
    private(set) var playing = false
    private(set) var ready = false
    private(set) var failure: String?

    private var player: AVPlayer?
    private var observer: Any?
    private var ended: Task<Void, Never>?
    private var wasPlaying = false
    private var held = false

    func load(_ media: Media, connection: Connection, length: Double?) async {
        stop()
        Music.shared.pause()
        duration = length ?? 0

        do {
            let authorization = try await connection.authorization(for: "GET", media.contentUrl)
            let asset = AVURLAsset(url: connection.url(at: media.contentUrl),
                                   options: ["AVURLAssetHTTPHeaderFieldsKey": ["Authorization": authorization]])
            let item = AVPlayerItem(asset: asset)
            let made = AVPlayer(playerItem: item)
            made.automaticallyWaitsToMinimizeStalling = false
            player = made
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
            try? AVAudioSession.sharedInstance().setActive(true)
            #endif

            observer = made.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] now in
                MainActor.assumeIsolated {
                    guard let self, !self.held else { return }
                    self.time = now.seconds.isFinite ? now.seconds : 0
                }
            }

            ended = Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: AVPlayerItem.didPlayToEndTimeNotification, object: item) {
                    self?.finished()
                }
            }

            while item.status == .unknown {
                try? await Task.sleep(for: .milliseconds(100))
                if Task.isCancelled { return }
            }

            if item.status == .failed {
                failure = item.error?.localizedDescription ?? "xixo did not hand over the recording."
                return
            }

            let known = try await item.asset.load(.duration).seconds
            if known.isFinite, known > 0 { duration = known }
            ready = true
        } catch {
            failure = error.localizedDescription
        }
    }

    func toggle() {
        guard let player else { return }
        if playing {
            player.pause()
        } else {
            if duration > 0, time >= duration - 0.3 { player.seek(to: .zero) }
            player.play()
        }
        playing.toggle()
    }

    func seek(to seconds: Double) {
        guard let player else { return }
        time = seconds
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        if !playing {
            player.play()
            playing = true
        }
    }

    func skip(by seconds: Double) {
        let target = min(max(time + seconds, 0), max(duration, 0))
        time = target
        player?.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func scrub(to seconds: Double) {
        time = seconds
    }

    func scrubbing(_ editing: Bool) {
        held = editing
        if editing {
            wasPlaying = playing
            player?.pause()
        } else {
            player?.seek(to: CMTime(seconds: time, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            if wasPlaying { player?.play() }
        }
    }

    func stop() {
        if let observer { player?.removeTimeObserver(observer) }
        ended?.cancel()
        player?.pause()
        player = nil
        observer = nil
        ended = nil
        playing = false
        ready = false
        time = 0
    }

    private func finished() {
        playing = false
        time = duration
    }
}
