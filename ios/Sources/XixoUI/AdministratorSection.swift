import SwiftUI
import XixoKit

struct AdministratorSection: View {
    let about: String
    let reload: () async -> Void

    @Environment(Store.self) private var store
    @State private var refused: String?

    var body: some View {
        Section {
            Button("Continue as an administrator") {
                Task {
                    refused = await store.gain([SignIn.administratorScope], reason: "Continue as an administrator of this xixo")
                    await reload()
                }
            }
            .disabled(store.busy)
        } footer: {
            Text(refused ?? "\(about) You stay signed in.")
        }
    }
}
