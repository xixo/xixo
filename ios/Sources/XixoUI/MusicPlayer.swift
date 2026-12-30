import SwiftUI
import XixoKit
#if os(iOS)
import AVKit
#endif

extension Color {
    init(_ tone: Tone?) {
        self = tone.map { Color(red: $0.red, green: $0.green, blue: $0.blue) } ?? Color(white: 0.22)
    }
}

struct PlayButton: View {
    let playing: Bool
    var loading = false
    var size: CGFloat = 56
    var circle: Color = .primary
    var glyph: Color = .white
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(circle)
                .frame(width: size, height: size)
                .overlay {
                    if loading {
                        ProgressView().tint(glyph)
                    } else {
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .font(.system(size: size * 0.4))
                            .foregroundStyle(glyph)
                            .offset(x: playing ? 0 : size * 0.035)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playing ? "Pause" : "Play")
    }
}

struct ToggleGlyph: View {
    let symbol: String
    let on: Bool
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .opacity(on ? 1 : 0.55)
                .frame(width: 44, height: 44)
                .overlay(alignment: .bottom) {
                    if on { Circle().frame(width: 4, height: 4).padding(.bottom, 3) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct MiniPlayer: View {
    let music: Music
    let docked: Bool
    let open: () -> Void
    let choose: () -> Void

    @State private var pulled: CGFloat = 0

    private var shape: UnevenRoundedRectangle {
        let foot: CGFloat = docked ? 0 : 10
        let head: CGFloat = docked ? 16 : 10
        return UnevenRoundedRectangle(topLeadingRadius: head, bottomLeadingRadius: foot, bottomTrailingRadius: foot,
                                      topTrailingRadius: head, style: .continuous)
    }

    var body: some View {
        if let track = music.track {
            HStack(spacing: 10) {
                Button(action: open) {
                    HStack(spacing: 10) {
                        Cover(data: music.artwork, size: 42, corner: 5, symbol: track.symbol)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(track.title)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            if let line = music.failure ?? music.speaker?.name ?? track.artist {
                                Text(line)
                                    .font(.footnote)
                                    .opacity(0.75)
                                    .lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Now playing, \(track.title)")
                .accessibilityHint("Opens the player")
                .accessibilityAction(named: "Stop") { music.stop() }

                #if os(iOS)
                SpeakerButton(music: music, size: 18, choose: choose).frame(width: 36, height: 44)
                #endif

                Button { music.toggle() } label: {
                    Group {
                        if music.loading {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: music.playing ? "pause.fill" : "play.fill")
                                .font(.system(size: 22))
                        }
                    }
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(music.playing ? "Pause" : "Play")
            }
            .foregroundStyle(.white)
            .padding(.leading, docked ? 16 : 8)
            .padding(.trailing, docked ? 12 : 6)
            .frame(height: docked ? 64 : 58)
            .overlay(alignment: .bottom) {
                Progress(share: music.duration > 0 ? music.time / music.duration : 0, height: 2)
                    .padding(.horizontal, docked ? 16 : 8)
            }
            .background { shape.fill(Color(music.tone)).ignoresSafeArea(edges: docked ? .bottom : []) }
            .offset(y: pulled)
            .opacity(1 - min(pulled / 80, 0.8))
            .padding(.horizontal, docked ? 0 : 8)
            .padding(.bottom, docked ? 0 : 6)
            .animation(.easeInOut(duration: 0.3), value: music.tone)
            .highPriorityGesture(
                DragGesture(minimumDistance: 16)
                    .onChanged { pulled = abs($0.translation.height) > abs($0.translation.width) ? max(0, $0.translation.height) : 0 }
                    .onEnded { drag in
                        let across = drag.translation.width, down = drag.translation.height
                        if abs(across) > abs(down), abs(across) > 60, music.listed {
                            across < 0 ? music.next() : music.previous()
                        } else if down > 40 {
                            music.stop()
                        } else if down < -30 {
                            open()
                        }
                        withAnimation(.snappy) { pulled = 0 }
                    }
            )
        }
    }
}

struct PlayerKey: View {
    let music: Music
    var size: CGFloat = 32
    var corner: CGFloat = 8
    let open: () -> Void

    var body: some View {
        if let track = music.track {
            Button(action: open) {
                Cover(data: music.artwork, size: size, corner: corner, symbol: track.symbol)
                    .opacity(music.playing || music.loading ? 1 : 0.5)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(music.playing ? "Playing" : "Paused"), \(track.title)")
            .accessibilityHint("Opens the player")
            .accessibilityAction(named: "Stop") { music.stop() }
            .contextMenu {
                Button { music.toggle() } label: {
                    Label(music.playing ? "Pause" : "Play", systemImage: music.playing ? "pause" : "play")
                }
                Button { music.stop() } label: { Label("Stop", systemImage: "stop") }
            }
        }
    }
}

struct PlayerBar: ViewModifier {
    let place: String?
    let overToolbar: Bool
    @Binding var open: Bool

    @State private var choosing = false
    @State private var wanted: MusicPage?
    @State private var visiting: MusicPage?

    private let music = Music.shared

    private var docked: Bool {
        #if os(iOS)
        if #available(iOS 26, *) { return !overToolbar }
        return true
        #else
        return false
        #endif
    }

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, alignment: .trailing, spacing: 0) {
                if music.failure != nil {
                    MiniPlayer(music: music, docked: docked) { open = true } choose: { choosing = true }
                } else if !overToolbar {
                    PlayerKey(music: music, size: 48, corner: 12) { open = true }
                        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                        .padding(.trailing, 20)
                        .padding(.bottom, 8)
                }
            }
            #if os(iOS)
            .sheet(isPresented: $choosing) { SpeakersView(music: music) }
            #endif
            .sheet(isPresented: $open, onDismiss: {
                visiting = wanted
                wanted = nil
            }) {
                NowPlaying(music: music) { page in
                    wanted = page.id == place ? nil : page
                    open = false
                }
                .presentationDragIndicator(.hidden)
            }
            .navigationDestination(item: $visiting) { page in
                if let connection = music.connection { MusicPageView(page: page, connection: connection) }
            }
    }
}

private struct OwnPlayerBar: ViewModifier {
    let place: String?
    @State private var open = false

    func body(content: Content) -> some View {
        content.modifier(PlayerBar(place: place, overToolbar: false, open: $open))
    }
}

extension View {
    func playerBar(on place: String? = nil) -> some View {
        modifier(OwnPlayerBar(place: place))
    }
}

struct Progress: View {
    let share: Double
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.3))
                Capsule().fill(.white).frame(width: space.size.width * min(max(share, 0), 1))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

struct Scrubber: View {
    let music: Music

    @State private var held: Double?

    private var length: Double { max(music.duration, 1) }
    private var now: Double { held ?? music.time }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { space in
                let share = min(max(now / length, 0), 1)
                Progress(share: share)
                    .frame(maxHeight: .infinity)
                    .overlay(alignment: .leading) {
                        Circle()
                            .fill(.white)
                            .frame(width: held == nil ? 12 : 18)
                            .offset(x: space.size.width * share - (held == nil ? 6 : 9))
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { held = min(max($0.location.x / space.size.width, 0), 1) * length }
                            .onEnded { _ in
                                if let held { music.seek(to: held) }
                                held = nil
                            }
                    )
            }
            .frame(height: 28)
            HStack {
                Text(Self.clock(now))
                Spacer()
                Text(Self.clock(music.duration))
            }
            .font(.caption.monospacedDigit())
            .opacity(0.7)
        }
        .disabled(music.duration == 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Position")
        .accessibilityValue("\(Self.clock(now)) of \(Self.clock(music.duration))")
        .accessibilityAdjustableAction { music.skip($0 == .increment ? 15 : -15) }
    }

    static func clock(_ seconds: Double) -> String {
        let total = Int(seconds.isFinite ? seconds : 0)
        let hours = total / 3600, minutes = (total % 3600) / 60, rest = total % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
    }
}

struct NowPlaying: View {
    let music: Music
    let visit: (MusicPage) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var showingQueue = false
    @State private var showingSpeakers = false
    @State private var pulled: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            top

            Spacer(minLength: 16)

            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    GeometryReader { space in Cover(data: music.artwork, size: space.size.width, corner: 8, symbol: music.track?.symbol ?? "music.note") }
                }
                .shadow(color: .black.opacity(0.35), radius: 20, y: 10)
                .offset(x: pulled)
                .opacity(1 - min(abs(pulled) / 400, 0.5))
                .contentShape(Rectangle())
                .simultaneousGesture(turning)
                .layoutPriority(1)

            Spacer(minLength: 16)

            if let track = music.track {
                VStack(alignment: .leading, spacing: 3) {
                    link(track.source) { Text(track.title).font(.title2.bold()).lineLimit(2) }
                    if let failure = music.failure {
                        Text(failure).opacity(0.75).lineLimit(2)
                    } else if let artist = track.artist {
                        link(track.maker) { Text(artist).opacity(0.75).lineLimit(1) }
                    }
                    if let chapter = music.detail?.chapter(at: music.time) {
                        Text(chapter.title).font(.subheadline).opacity(0.75).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            SkippedNote(music: music).padding(.top, 10)

            Scrubber(music: music).padding(.top, 14)

            controls.padding(.top, 8).padding(.horizontal, -10)

            bottom.padding(.top, 14).padding(.horizontal, -10)
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .foregroundStyle(.white)
        .background {
            ZStack {
                Color(white: 0.07)
                LinearGradient(colors: [Color(music.tone), Color(music.tone).opacity(0.25)], startPoint: .top, endPoint: .bottom)
            }
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.3), value: music.tone)
        }
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $showingQueue) { QueueView(music: music) }
        #if os(iOS)
        .sheet(isPresented: $showingSpeakers) { SpeakersView(music: music) }
        #endif
        .onChange(of: music.track == nil) { _, gone in if gone { dismiss() } }
    }

    private var top: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 44, height: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Close")

            Spacer()
            if let track = music.track, let from = track.show?.title ?? track.album {
                link(track.source) {
                    VStack(spacing: 1) {
                        Text(track.show == nil ? "Playing from album" : "Playing from podcast").font(.caption2).opacity(0.75)
                        Text(from).font(.footnote.weight(.semibold)).lineLimit(1)
                    }
                    .frame(minHeight: 44)
                }
            }
            Spacer()

            Menu {
                if music.track?.spot != nil {
                    Toggle("Skip ads", isOn: Binding(get: { music.skipsAds }, set: { music.skipAds($0) }))
                    if music.speaker == nil {
                        Toggle("Skip silence", isOn: Binding(get: { music.skipsSilence }, set: { music.skipSilence($0) }))
                    }
                }
                if let source = music.track?.source {
                    Button(music.track?.show == nil ? "Go to album" : "Go to podcast", systemImage: music.track?.symbol ?? "music.note") { visit(source) }
                }
                if music.track?.show == nil, let maker = music.track?.maker {
                    Button("Go to artist", systemImage: "music.microphone") { visit(maker) }
                }
                Button("Stop playing", systemImage: "stop.fill") { music.stop() }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 44, height: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("More")
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func link(_ page: MusicPage?, @ViewBuilder label: () -> some View) -> some View {
        if let page {
            Button { visit(page) } label: { label().contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .multilineTextAlignment(.leading)
        } else {
            label()
        }
    }

    private var turning: some Gesture {
        DragGesture(minimumDistance: 24)
            .onChanged { drag in
                guard music.listed, abs(drag.translation.width) > abs(drag.translation.height) else { return }
                pulled = drag.translation.width
            }
            .onEnded { drag in
                let far = pulled
                withAnimation(.spring(duration: 0.3)) { pulled = 0 }
                guard abs(far) > 80 else { return }
                if far < 0 { music.next() } else { music.previous() }
            }
    }

    private var controls: some View {
        HStack {
            if music.listed {
                ToggleGlyph(symbol: "shuffle", on: music.shuffled, label: "Shuffle") { music.shuffle() }
                Spacer()
                glyph("backward.end.fill", "Previous track") { music.previous() }
            } else {
                Color.clear.frame(width: 44, height: 44)
                Spacer()
                glyph("gobackward.15", "Back 15 seconds") { music.skip(-15) }
            }
            Spacer()
            PlayButton(playing: music.playing, loading: music.loading, size: 66, circle: .white, glyph: .black) { music.toggle() }
            Spacer()
            if music.listed {
                glyph("forward.end.fill", "Next track") { music.next() }
                    .disabled(!music.hasNext)
                    .opacity(music.hasNext ? 1 : 0.3)
            } else {
                glyph("goforward.30", "Forward 30 seconds") { music.skip(30) }
            }
            Spacer()
            if music.track?.spot != nil {
                speeds
            } else {
                ToggleGlyph(symbol: music.repeats == .one ? "repeat.1" : "repeat", on: music.repeats != .off, label: repeatLabel) {
                    music.repeatNext()
                }
            }
        }
    }

    @ViewBuilder
    private var speeds: some View {
        if music.speaker == nil {
            Menu {
                Picker("Speed", selection: Binding(get: { music.speed }, set: { music.play(at: $0) })) {
                    ForEach(Music.speeds, id: \.self) { Text("\($0.formatted())×").tag($0) }
                }
            } label: {
                Text("\(music.speed.formatted())×")
                    .font(.system(size: 17, weight: .semibold).monospacedDigit())
                    .frame(width: 52, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Speed, \(music.speed.formatted()) times")
        } else {
            Color.clear.frame(width: 52, height: 44)
        }
    }

    private var repeatLabel: String {
        switch music.repeats {
        case .off: "Repeat, off"
        case .all: "Repeat, all"
        case .one: "Repeat, one track"
        }
    }

    private var bottom: some View {
        HStack {
            #if os(iOS)
            SpeakerButton(music: music, named: true) { showingSpeakers = true }.frame(minWidth: 44, minHeight: 44)
            #endif
            Spacer()
            if music.track?.spot != nil { EpisodeTools(music: music, connection: music.connection) }
            if music.listed {
                glyph("list.bullet", "Queue", size: 20) { showingQueue = true }
            }
        }
        .frame(height: 44)
    }

    private func glyph(_ symbol: String, _ label: String, size: CGFloat = 28, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct QueueView: View {
    let music: Music

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let track = music.track {
                    Section("Now playing") { row(track) }
                }
                let coming = Array(music.queue.enumerated().dropFirst(music.index + 1))
                if !coming.isEmpty {
                    Section("Next") {
                        ForEach(coming, id: \.offset) { place, track in
                            Button { music.jump(to: place) } label: { row(track).contentShape(Rectangle()) }
                                .buttonStyle(.plain)
                                .swipeActions {
                                    Button("Remove", role: .destructive) { music.drop(at: place) }
                                }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("Queue")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func row(_ track: Music.Track) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(track.title).lineLimit(1)
            if let artist = track.artist {
                Text(artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Cover: View {
    let data: Data?
    let size: CGFloat
    var corner: CGFloat = 8
    var symbol = "music.note"

    var body: some View {
        Group {
            if let data, let image = Image(data: data) {
                image.resizable().scaledToFill().allowsHitTesting(false)
            } else {
                ZStack {
                    Rectangle().fill(Color(white: 0.3))
                    Image(systemName: symbol)
                        .font(.system(size: size * 0.4, weight: .light))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .accessibilityHidden(true)
    }
}

#if os(iOS)
struct SpeakerButton: View {
    let music: Music
    var size: CGFloat = 20
    var named = false
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 8) {
                Image(systemName: "hifispeaker.and.homepod")
                    .font(.system(size: size, weight: .semibold))
                if named, let name = music.speaker?.name {
                    Text(name).font(.footnote.weight(.semibold)).lineLimit(1)
                }
            }
            .padding(.leading, named ? 10 : 0)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(music.speaker.map { "Playing on \($0.name)" } ?? "Choose a speaker")
    }
}

struct SpeakersView: View {
    let music: Music

    @Environment(\.dismiss) private var dismiss
    @State private var chromecasts: [CastDevice] = []
    @State private var sonos: [CastDevice] = []
    @State private var looked = false

    private var nearby: [CastDevice] { sonos + chromecasts }

    private var shown: [CastDevice] {
        guard let speaker = music.speaker, !nearby.contains(where: { $0.id == speaker.id }) else { return nearby }
        return [speaker] + nearby
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row("This \(UIDevice.current.model)", "iphone", on: music.speaker == nil) { music.playHere() }
                    ForEach(shown) { device in
                        row(device.name, device.kind == .sonos ? "hifispeaker.fill" : "tv.and.hifispeaker.fill", on: music.speaker?.id == device.id) { music.cast(to: device) }
                    }
                    if shown.isEmpty, !looked {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Looking for speakers").foregroundStyle(.secondary)
                        }
                    }
                    Label("AirPlay", systemImage: "airplay.audio")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .overlay { RouteButton() }
                } footer: {
                    if music.speaker?.kind == .sonos {
                        Text("Your songs replace the queue on Sonos.")
                    } else if shown.isEmpty, looked {
                        Text("No Sonos or Chromecast found. Check that your phone is on the same Wi-Fi, and that xixo is on under Settings, Privacy & Security, Local Network.")
                    }
                }
                if music.speaker != nil {
                    Section("Volume") {
                        Slider(value: Binding(get: { music.volume }, set: { music.turn(volume: $0) }), in: 0...1) {
                            Text("Volume")
                        } minimumValueLabel: {
                            Image(systemName: "speaker.fill")
                        } maximumValueLabel: {
                            Image(systemName: "speaker.wave.3.fill")
                        }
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
            for await found in CastDevice.nearby(.chromecast) { chromecasts = found }
        }
        .task {
            for await found in CastDevice.nearby(.sonos) { sonos = found }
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

struct RouteButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .clear
        view.activeTintColor = .clear
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}
#endif
