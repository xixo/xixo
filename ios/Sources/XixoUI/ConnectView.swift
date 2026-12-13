import SwiftUI
import XixoKit

struct ConnectView: View {
    static let verbs = ["make", "see", "watch", "read", "write", "send", "buy", "share", "keep"]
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

                    line
                        .padding(.top, 22)

                    Text("Yours to \(Self.verbs[at])")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.78))
                        .padding(.top, 14)
                        .contentTransition(.identity)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("The address of your xixo")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.white.opacity(0.78))
                        TextField("", text: $address, prompt: Text("xixo.example.com").foregroundStyle(.white.opacity(0.45)))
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
            guard !still else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.beat)
                withAnimation(.easeInOut(duration: 0.32)) { at = (at + 1) % Self.verbs.count }
            }
        }
    }

    private var line: some View {
        ZStack(alignment: .leading) {
            ForEach(Array(Self.verbs.enumerated()), id: \.offset) { index, verb in
                (Text("xixo.network/").foregroundStyle(.white.opacity(0.62)) + Text(verb).foregroundStyle(.white))
                    .opacity(index == at ? 1 : 0)
                    .offset(y: index == at ? 0 : 8)
            }
        }
        .font(.system(size: 36, weight: .bold))
        .tracking(-1)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityLabel("xixo.network, yours to \(Self.verbs.joined(separator: ", "))")
    }

    private func connect() {
        editing = false
        Task { await store.signIn(address: address) }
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
