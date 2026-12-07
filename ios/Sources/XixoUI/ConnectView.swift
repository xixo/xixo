import SwiftUI
import XixoKit

struct ConnectView: View {
    @Environment(Store.self) private var store
    @AppStorage("address") private var address = ""
    @FocusState private var editing: Bool

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("xixo")
                        .font(.system(size: 40, weight: .bold))
                    Text("One searchable index across everything you keep.")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("The address of your xixo")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.secondary)
                    TextField("xixo.example.com", text: $address)
                        .textFieldStyle(.plain)
                        .font(.title3)
                        .addressKeyboard()
                        .focused($editing)
                        .onSubmit { connect() }
                        .padding(14)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                Button(action: connect) {
                    Group {
                        if store.busy {
                            ProgressView().tint(.white)
                        } else {
                            Text("Sign in")
                        }
                    }
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.busy || address.trimmingCharacters(in: .whitespaces).isEmpty)

                if let failure = store.failure {
                    Text(failure)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .frame(maxWidth: 420)
            .padding(24)

            Spacer()
            Spacer()
        }
        .onAppear { editing = address.isEmpty }
    }

    private func connect() {
        editing = false
        Task { await store.signIn(address: address) }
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
