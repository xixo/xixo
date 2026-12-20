import MasksUI
import SwiftUI
import XixoKit

struct AdministratorSection: View {
    let about: String
    let reload: () async -> Void

    @Environment(Store.self) private var store

    var body: some View {
        PermissionSection("Continue as an administrator", scopes: [SignIn.administratorScope], reason: "Continue as an administrator of this xixo",
                          about: "\(about) You stay signed in.",
                          refusal: "This account is not an administrator. Ask an administrator of this xixo to make it one.",
                          store: store.masks, gained: reload)
    }
}
