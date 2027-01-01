import MasksUI
import SwiftUI
import XixoKit

struct ConnectView: View {
    static let verbs: [(word: String, tone: Color)] = [
        ("make", Color(tone: 0x8093CC)), ("see", Color(tone: 0xA684C4)), ("watch", Color(tone: 0x4FABB4)),
        ("read", Color(tone: 0xE2705F)), ("write", Color(tone: 0x5F9FD0)), ("send", Color(tone: 0xDD8A52)),
        ("take", Color(tone: 0x4FABB4)), ("share", Color(tone: 0x6FB583)), ("keep", Color(tone: 0x7D8F96)),
    ]
    static let beat: Duration = .milliseconds(2100)

    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var still
    @AppStorage("address") private var address = ""
    @FocusState private var editing: Bool
    @State private var at = 0
    @State private var elsewhere = false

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

                    if elsewhere {
                        TextField("", text: $address, prompt: Text("xixo.example.com").foregroundStyle(.white.opacity(0.45)))
                            .textFieldStyle(.plain)
                            .font(.title3)
                            .foregroundStyle(.white)
                            .tint(.white)
                            .addressKeyboard()
                            .focused($editing)
                            .onSubmit { Task { await connect() } }
                            .padding(14)
                            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .accessibilityLabel("Address")
                            .padding(.top, 36)
                    }

                    SignInButton(store: store.masks) { await connect() }
                        .buttonStyle(WhiteCapsule())
                        .disabled(elsewhere && address.trimmingCharacters(in: .whitespaces).isEmpty)
                        .padding(.top, elsewhere ? 16 : 36)

                    Button(elsewhere ? "Use xixo.network" : "Use another address") {
                        elsewhere.toggle()
                        editing = elsewhere
                    }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white.opacity(0.78))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .buttonStyle(.plain)
                    .padding(.top, 4)

                    if !store.logins.isEmpty { back.padding(.top, 28) }
                }
                .frame(maxWidth: 420, alignment: .leading)
                .padding(24)

                Spacer()
                Spacer()
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { elsewhere = !address.trimmingCharacters(in: .whitespaces).isEmpty && !hosted }
        .choosesPlace(store)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.beat)
                at = (at + 1) % Self.verbs.count
            }
        }
    }

private var back: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Signed in")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.78))
            ForEach(store.logins) { login in
                Button {
                    Task { await store.open(login) }
                } label: {
                    HStack(spacing: 8) {
                        Text(login.name).font(.body.weight(.semibold))
                        if let person = login.person { Text(person).opacity(0.7) }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").font(.footnote).opacity(0.7)
                    }
                    .foregroundStyle(.white)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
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
                        .offset(y: index == at || still ? 0 : 12)
                }
            }
            .animation(.easeInOut(duration: 0.32), value: at)
        }
        .font(.custom("HelveticaNeue-Bold", size: 40))
        .tracking(-1.2)
        .foregroundStyle(.white)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityLabel("Yours to \(Self.verbs.map(\.word).joined(separator: ", "))")
    }

    private var hosted: Bool {
        (try? Address.origin(from: address)) == Address.hosted
    }

    private func connect() async {
        editing = false
        await store.signIn(address: elsewhere ? address : Address.display(Address.hosted))
    }
}

struct WaitingView: View {
    let waiting: Store.Waiting

    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var looking = false
    @State private var name = ""
    @State private var code = ""
    @State private var creating = false
    @State private var refused: String?

    private var founds: Bool { waiting.service.founds }

    private var headline: String {
        if founds { return "Create your xixo." }
        return waiting.invited.isEmpty ? "You have no xixo here yet." : "You are invited."
    }

    var body: some View {
        ZStack {
            Color.accentColor.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                VStack(alignment: .leading, spacing: 0) {
                    Mark()
                        .stroke(.white, style: StrokeStyle(lineWidth: 46 * 72 / 288, lineCap: .round, lineJoin: .round))
                        .frame(width: 72, height: 48)

                    Text(waiting.name)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.top, 18)

                    Text(headline)
                        .font(.custom("HelveticaNeue-Bold", size: 34))
                        .tracking(-1)
                        .foregroundStyle(.white)
                        .padding(.top, 6)

                    ForEach(waiting.invited) { place in
                        Button {
                            openURL(waiting.service.issuer)
                        } label: {
                            HStack(spacing: 8) {
                                Text(place.name).font(.body.weight(.semibold))
                                Spacer(minLength: 8)
                                Text("Accept").opacity(0.78)
                                Image(systemName: "arrow.up.right").font(.footnote).opacity(0.7)
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 50)
                            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, place == waiting.invited.first ? 28 : 8)
                    }

                    if founds {
                        create.padding(.top, 28)
                    } else {
                        Button {
                            Task { await look() }
                        } label: {
                            Text("Check again")
                                .opacity(looking ? 0 : 1)
                                .frame(maxWidth: .infinity)
                                .overlay { if looking { ProgressView() } }
                        }
                        .buttonStyle(WhiteCapsule())
                        .disabled(looking)
                        .padding(.top, 28)
                    }

                    Button("Sign out") { Task { await store.leave() } }
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.white.opacity(0.78))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                }
                .frame(maxWidth: 420, alignment: .leading)
                .padding(24)

                Spacer()
                Spacer()
            }
        }
        .preferredColorScheme(.dark)
        .choosesPlace(store)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await look() } }
        }
    }

    private var create: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                TextField("", text: $name, prompt: Text("name").foregroundStyle(.white.opacity(0.45)))
                    .textFieldStyle(.plain)
                    .addressKeyboard()
                    .accessibilityLabel("Name")
                Text(".\(waiting.name)").foregroundStyle(.white.opacity(0.7)).lineLimit(1)
            }
            .font(.title3)
            .foregroundStyle(.white)
            .tint(.white)
            .padding(14)
            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            if waiting.service.asksForCode {
                TextField("", text: $code, prompt: Text("Invite code").foregroundStyle(.white.opacity(0.45)))
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .foregroundStyle(.white)
                    .tint(.white)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.characters)
                    #endif
                    .accessibilityLabel("Invite code")
                    .padding(14)
                    .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            if let refused {
                Text(refused).font(.footnote.weight(.medium)).foregroundStyle(.white)
            }

            Button {
                Task { await found() }
            } label: {
                Text("Create")
                    .opacity(creating ? 0 : 1)
                    .frame(maxWidth: .infinity)
                    .overlay { if creating { ProgressView() } }
            }
            .buttonStyle(WhiteCapsule())
            .disabled(creating || name.trimmingCharacters(in: .whitespaces).isEmpty
                      || (waiting.service.asksForCode && code.trimmingCharacters(in: .whitespaces).isEmpty))
            .padding(.top, 6)
        }
    }

    private func found() async {
        creating = true
        refused = await store.found(name: name.trimmingCharacters(in: .whitespaces).lowercased(), code: code)
        creating = false
    }

    private func look() async {
        guard !looking else { return }

        looking = true
        await store.look()
        looking = false
    }
}

extension View {
    func choosesPlace(_ store: Store) -> some View {
        confirmationDialog("Open", isPresented: Binding(get: { store.choosing != nil }, set: { if !$0 { store.choosing = nil } }),
                           presenting: store.choosing) { choosing in
            ForEach(choosing.places) { place in
                Button(place.name) { Task { await store.signIn(to: place, in: choosing.service) } }
            }
        }
    }
}

struct WhiteCapsule: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(Color.accentColor)
            .tint(Color.accentColor)
            .frame(height: 50)
            .background(.white, in: Capsule())
            .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.6)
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
