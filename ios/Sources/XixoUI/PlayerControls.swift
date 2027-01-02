import AVKit
import SwiftUI
import XixoKit

struct PlayerState {
    var time: Double = 0
    var duration: Double = 0
    var buffered: Double = 0
    var playing = false
    var waiting = false
    var screen: String?
    var finished = false
    var failure: String?
    var lines: Int?
}

struct PlayerControls: View {
    static let speeds: [Float] = [0.5, 1, 1.25, 1.5, 2]

    let title: String
    let state: PlayerState
    let sizes: [VideoSize]
    @Binding var size: VideoSize
    @Binding var speed: Float
    let floats: Bool
    let touch: () -> Void
    let toggle: () -> Void
    let seek: (Double) -> Void
    let float: () -> Void
    let close: () -> Void
    let choose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.4).ignoresSafeArea().allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 14) {
                top
                Text(title)
                    .font(.headline)
                    .lineLimit(2)
                    .shadow(color: .black.opacity(0.5), radius: 6, y: 1)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if state.failure == nil {
                    VideoScrubber(time: state.time, duration: state.duration, buffered: state.buffered, touch: touch, seek: seek)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            if state.failure == nil { middle }
        }
        .foregroundStyle(.white)
    }

    private var top: some View {
        HStack(spacing: 10) {
            round("xmark", "Close", action: close)
            Spacer()
            #if os(iOS)
            if floats, state.screen == nil {
                round("pip.enter", "Picture in picture", action: float)
            }
            if sizes.count > 1 || state.screen == nil {
                Menu {
                    if sizes.count > 1 {
                        Picker("Quality", selection: $size) {
                            ForEach(sizes) { Text($0.title).tag($0) }
                        }
                    }
                    if state.screen == nil {
                        Picker("Speed", selection: $speed) {
                            ForEach(Self.speeds, id: \.self) { Text(Self.named($0)).tag($0) }
                        }
                    }
                } label: {
                    Text(chosen)
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .padding(.horizontal, 13)
                        .frame(height: 36)
                        .background(.white.opacity(0.16), in: Capsule())
                        .contentShape(Capsule())
                }
                .accessibilityLabel("Quality and speed, \(chosen)")
            }
            round(state.screen == nil ? "airplay.video" : "tv.fill", state.screen.map { "Playing on \($0)" } ?? "Play on a TV", action: choose)
            #endif
        }
    }

    private var chosen: String {
        var parts: [String] = []
        if sizes.count > 1 {
            if size != .auto {
                parts.append(size.title)
            } else if let lines = state.lines, state.screen == nil {
                parts.append("Auto \(lines)p")
            } else {
                parts.append("Auto")
            }
        }
        if speed != 1 || parts.isEmpty { parts.append(Self.named(speed)) }

        return parts.joined(separator: " · ")
    }

    static func named(_ speed: Float) -> String {
        speed == speed.rounded() ? "\(Int(speed))×" : "\(speed.formatted())×"
    }

    private var middle: some View {
        HStack(spacing: 40) {
            glyph("gobackward.10", 30, "Back 10 seconds") { seek(max(state.time - 10, 0)) }
            ZStack {
                if state.waiting {
                    ProgressView().controlSize(.large).tint(.white)
                } else {
                    glyph(state.playing ? "pause.fill" : "play.fill", 50, state.playing ? "Pause" : "Play", action: toggle)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .frame(width: 88, height: 88)
            glyph("goforward.10", 30, "Forward 10 seconds") { seek(state.duration > 0 ? min(state.time + 10, state.duration) : state.time + 10) }
        }
        .shadow(color: .black.opacity(0.35), radius: 10)
    }

    private func glyph(_ symbol: String, _ points: CGFloat, _ label: String, action: @escaping () -> Void) -> some View {
        Button {
            touch()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: points, weight: .medium))
                .frame(width: 76, height: 76)
                .contentShape(Rectangle())
        }
        .buttonStyle(Pressed())
        .accessibilityLabel(label)
    }

    private func round(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button {
            touch()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 36, height: 36)
                .background(.white.opacity(0.16), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(Pressed())
        .accessibilityLabel(label)
    }
}

struct Pressed: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

struct VideoScrubber: View {
    let time: Double
    let duration: Double
    let buffered: Double
    let touch: () -> Void
    let seek: (Double) -> Void

    @State private var held: Double?
    @State private var sent: (to: Double, at: Date)?

    private var length: Double { max(duration, 1) }

    private var now: Double {
        if let held { return held }
        if let sent, Date().timeIntervalSince(sent.at) < 1.5 { return sent.to }
        return time
    }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { space in
                let share = min(max(now / length, 0), 1)
                let loaded = min(max(buffered / length, share), 1)
                let wide = space.size.width

                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.22))
                    Capsule().fill(.white.opacity(0.35)).frame(width: wide * loaded)
                    Capsule().fill(.white).frame(width: wide * share)
                }
                .frame(height: held == nil ? 4 : 8)
                .frame(maxHeight: .infinity)
                .overlay(alignment: .leading) {
                    Circle()
                        .fill(.white)
                        .frame(width: held == nil ? 12 : 20)
                        .offset(x: wide * share - (held == nil ? 6 : 10))
                }
                .overlay(alignment: .topLeading) {
                    if let held {
                        Text(Scrubber.clock(held))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .padding(.horizontal, 10)
                            .frame(width: 84, height: 32)
                            .background(.black.opacity(0.7), in: Capsule())
                            .offset(x: min(max(wide * share - 42, 0), wide - 84), y: -38)
                            .transition(.opacity)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged {
                            touch()
                            held = min(max($0.location.x / wide, 0), 1) * length
                        }
                        .onEnded { _ in
                            if let held {
                                sent = (held, Date())
                                seek(held)
                            }
                            held = nil
                        }
                )
                .animation(.spring(duration: 0.2), value: held == nil)
            }
            .frame(height: 28)
            HStack {
                Text(Scrubber.clock(now))
                Spacer()
                Text(duration > 0 ? "-" + Scrubber.clock(max(duration - now, 0)) : "")
            }
            .font(.caption.monospacedDigit())
            .opacity(0.8)
        }
        .disabled(duration <= 0)
        .sensoryFeedback(.selection, trigger: held == nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Place in the video")
        .accessibilityValue("\(Scrubber.clock(now)) of \(Scrubber.clock(duration))")
        .accessibilityAdjustableAction { seek(max(now + ($0 == .increment ? 15 : -15), 0)) }
    }
}

struct Skipped: View {
    let seconds: Int

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: seconds < 0 ? "backward.fill" : "forward.fill").font(.system(size: 24))
            Text("\(abs(seconds)) seconds").font(.footnote.weight(.semibold).monospacedDigit())
        }
        .foregroundStyle(.white)
        .frame(width: 132, height: 132)
        .background(.white.opacity(0.18), in: Circle())
        .accessibilityHidden(true)
    }
}

struct Placard: View {
    let state: PlayerState

    var body: some View {
        VStack(spacing: 14) {
            if state.failure != nil {
                Image(systemName: "tv")
                    .font(.system(size: 56, weight: .light))
                    .opacity(0.7)
            }
            if let screen = state.screen {
                Text(state.finished ? "Finished on \(screen)" : "Playing on \(screen)").font(.headline)
            }
            if let failure = state.failure {
                Text(failure)
                    .opacity(0.7)
                    .multilineTextAlignment(.center)
            }
        }
        .foregroundStyle(.white)
        .padding(32)
        .frame(maxWidth: 520)
        .offset(y: state.failure == nil ? -76 : 0)
    }
}

#if os(iOS)
@MainActor
final class Floating {
    var window: AVPictureInPictureController?

    static var possible: Bool { AVPictureInPictureController.isPictureInPictureSupported() }

    func toggle() {
        guard let window else { return }

        if window.isPictureInPictureActive {
            window.stopPictureInPicture()
        } else {
            window.startPictureInPicture()
        }
    }
}

struct VideoSurface: UIViewRepresentable {
    let player: AVPlayer
    var filling = false
    var floating: Floating?

    final class Surface: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
    }

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.backgroundColor = .black
        show(on: view)
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {
        show(on: view)
    }

    private func show(on view: Surface) {
        guard let layer = view.layer as? AVPlayerLayer else { return }

        layer.videoGravity = filling ? .resizeAspectFill : .resizeAspect
        guard layer.player !== player else { return }

        layer.player = player
        if let floating, Floating.possible {
            floating.window = AVPictureInPictureController(playerLayer: layer)
            floating.window?.canStartPictureInPictureAutomaticallyFromInline = true
        }
    }
}
#else
struct VideoSurface: NSViewRepresentable {
    let player: AVPlayer

    var filling = false

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.player = player
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }
}
#endif
