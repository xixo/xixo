import SwiftUI
import XixoKit

struct ConnectView: View {
    static let verbs: [(word: String, tone: Color)] = [
        ("make", Color(tone: 0x8093CC)), ("see", Color(tone: 0xA684C4)), ("watch", Color(tone: 0x4FABB4)),
        ("read", Color(tone: 0xE2705F)), ("write", Color(tone: 0x5F9FD0)), ("send", Color(tone: 0xDD8A52)),
        ("buy", Color(tone: 0xC67D9E)), ("share", Color(tone: 0x6FB583)), ("keep", Color(tone: 0x7D8F96)),
    ]
    static let beat: Duration = .milliseconds(2100)

    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var still
    @AppStorage("address") private var address = ""
    @FocusState private var editing: Bool
    @State private var at = 0

    var body: some View {
        ZStack {
            Color.accentColor.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                VStack(alignment: .leading, spacing: 0) {
                    Mark()
                        .stroke(.white, style: StrokeStyle(lineWidth: 46 * 72 / 288, lineCap: .round, lineJoin: .round))
                        .frame(width: 72, height: 48)

                    Text("xixo.network")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.top, 18)

                    line
                        .padding(.top, 6)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Enter your xixo address")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.white.opacity(0.78))
                        TextField("", text: $address, prompt: Text("username or xixo.example.com").foregroundStyle(.white.opacity(0.45)))
                            .textFieldStyle(.plain)
                            .font(.title3)
                            .foregroundStyle(.white)
                            .tint(.white)
                            .addressKeyboard()
                            .focused($editing)
                            .onSubmit { connect() }
                            .padding(14)
                            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .padding(.top, 36)

                    Button(action: connect) {
                        Group {
                            if store.busy {
                                ProgressView().tint(Color.accentColor)
                            } else {
                                Text("Sign in")
                            }
                        }
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(.white, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .opacity(store.busy || address.trimmingCharacters(in: .whitespaces).isEmpty ? 0.6 : 1)
                    .disabled(store.busy || address.trimmingCharacters(in: .whitespaces).isEmpty)
                    .padding(.top, 16)

                    if let failure = store.failure {
                        Text(failure)
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.top, 12)
                    }
                }
                .frame(maxWidth: 420, alignment: .leading)
                .padding(24)

                Spacer()
                Spacer()
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { editing = address.isEmpty }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.beat)
                withAnimation(still ? .easeInOut(duration: 0.32).speed(2) : .easeInOut(duration: 0.32)) {
                    at = (at + 1) % Self.verbs.count
                }
            }
        }
    }

    private var line: some View {
        HStack(spacing: 0) {
            Text("Yours to ")
            ZStack(alignment: .leading) {
                ForEach(Array(Self.verbs.enumerated()), id: \.offset) { index, verb in
                    (Text(verb.word).foregroundStyle(verb.tone) + Text("…"))
                        .opacity(index == at ? 1 : 0)
                        .offset(y: index == at || still ? 0 : 10)
                }
            }
        }
        .font(.custom("HelveticaNeue-Bold", size: 40))
        .tracking(-1.2)
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityLabel("Yours to \(Self.verbs.map(\.word).joined(separator: ", "))")
    }

    private func connect() {
        editing = false
        Task { await store.signIn(address: address) }
    }
}

extension Color {
    init(tone hex: UInt32, mixedWithWhite white: Double = 0.3) {
        let channel = { (shift: UInt32) in Double((hex >> shift) & 0xFF) / 255 * (1 - white) + white }
        self.init(red: channel(16), green: channel(8), blue: channel(0))
    }
}

struct Mark: Shape {
    static let box = CGRect(x: 86, y: 134, width: 288, height: 192)

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width / Self.box.width, rect.height / Self.box.height)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + (x - Self.box.minX) * scale, y: rect.minY + (y - Self.box.minY) * scale)
        }

        var path = Path()
        path.move(to: at(109, 160))
        path.addLine(to: at(230, 303))
        path.addLine(to: at(351, 160))
        path.move(to: at(109, 300))
        path.addLine(to: at(230, 157))
        path.addLine(to: at(351, 300))
        return path
    }
}

extension View {
    func addressKeyboard() -> some View {
        #if os(iOS)
        self
            .keyboardType(.URL)
            .textContentType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        #else
        self.autocorrectionDisabled()
        #endif
    }
}
