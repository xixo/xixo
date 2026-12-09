import SwiftUI
import Masks
import XixoKit

struct SettingsView: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var account: Account?
    @State private var confirming = false
    @State private var page: Pages?

    var body: some View {
        NavigationStack {
            Form {
                if let account {
                    Section("Signed in") {
                        if let person = account.person {
                            LabeledContent("Name", value: person.shown)
                            if let email = person.email {
                                LabeledContent("Email", value: email)
                            }
                        }
                        LabeledContent("xixo", value: Address.display(connection.origin))
                        LabeledContent("Signs in through", value: Address.display(account.issuer.issuer))
                    }

                    Section("This app may") {
                        ForEach(account.scopes.filter { $0.hasPrefix("xixo:") }, id: \.self) { scope in
                            Text(scope).font(.callout.monospaced())
                        }
                    }
                }

                Section {
                    PageLinks(opened: $page)
                } header: {
                    Text("In the browser")
                } footer: {
                    Text("Resources, organizers, and the rest of xixo's settings open in a browser view, signed in through masks.")
                }

                PhoneSettings(connection: connection)

                LockToggle()

                Section {
                    Button("Sign out", role: .destructive) { confirming = true }
                        .disabled(store.busy)
                } footer: {
                    Text("Signing out removes this app's registration from masks and forgets its tokens on this device.")
                }

                Section {
                    LabeledContent("Version", value: Self.version)
                }
            }
            .navigationTitle("Account")
            .webPages($page, connection: connection)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task { account = await connection.account() }
            .confirmationDialog("Sign out of xixo?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) {
                    Task {
                        await store.signOut()
                        dismiss()
                    }
                }
            }
        }
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "0"
        let build = info?["CFBundleVersion"] as? String ?? "0"
        return "\(short) (\(build))"
    }
}
