import SwiftUI
import Masks
import MasksUI
import XixoKit

struct SettingsView: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var account: Account?
    @State private var problems: Int?
    @State private var administrator: Bool?
    @State private var closable = false
    @State private var closing = false
    @State private var typed = ""
    @State private var closeFailure: String?

    var body: some View {
        NavigationStack {
            Form {
                if let account {
                    Section("Signed in") {
                        if let person = account.person {
                            LabeledContent("Name", value: person.shown)
                            if let nickname = person.nickname, nickname != person.shown {
                                LabeledContent("Username", value: nickname)
                            }
                            if let email = person.email, email != person.shown {
                                LabeledContent("Email", value: email)
                            }
                        }
                        LabeledContent("xixo", value: Address.display(connection.origin))
                        LabeledContent("Signs in through", value: Address.display(account.issuer.issuer))
                        NavigationLink {
                            ScopesView(scopes: account.scopes.filter { $0.hasPrefix("xixo:") })
                        } label: {
                            LabeledContent("Scopes", value: "\(account.scopes.filter { $0.hasPrefix("xixo:") }.count)")
                        }
                    }
                }

                if let problems {
                    Section {
                        NavigationLink { HealthView(connection: connection) } label: {
                            LabeledContent {
                                if problems > 0 {
                                    Text(problems.formatted()).accessibilityLabel("\(problems) open \(problems == 1 ? "problem" : "problems")")
                                }
                            } label: {
                                Label("Health", systemImage: "waveform.path.ecg")
                            }
                        }
                    }
                }

                if administrator == false {
                    AdministratorSection(about: "Administrators can see the health of this xixo and change its settings.", reload: load)
                }

                PhoneSettings(connection: connection)

                LockToggle()

                ServerSettings(connection: connection)

                Section {
                    SignOutButton(of: "xixo", busy: store.busy) {
                        await store.signOut()
                        dismiss()
                    }
                } footer: {
                    Text("Signing out removes this app's registration from masks and forgets its tokens on this device.")
                }

                if let account {
                    Section {
                        Link("Manage or delete account", destination: account.issuer.issuer)
                        if closable {
                            Button("Delete this xixo…", role: .destructive) { closing = true }
                        }
                    } footer: {
                        if let closeFailure { Text(closeFailure).foregroundStyle(.red) }
                    }
                }

                Section {
                    LabeledContent("Version", value: Self.version)
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Delete \(name)", isPresented: $closing) {
                TextField("Name", text: $typed)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                Button("Delete", role: .destructive) { Task { await close() } }
                Button("Cancel", role: .cancel) { typed = "" }
            } message: {
                Text("Everything in this xixo is erased for everyone in it. This cannot be undone. Type \(name) to delete it.")
            }
            .task {
                await load()
            }
        }
    }

    private func load() async {
        account = await connection.account()
        if let held = try? await connection.run(Operations.problemCount) {
            problems = held.open
            administrator = held.administrator
            closable = held.closable == true
        }
    }

    private var name: String {
        connection.origin.host()?.split(separator: ".").first.map(String.init) ?? "xixo"
    }

    private func close() async {
        defer { typed = "" }

        do {
            _ = try await connection.run(Operations.closeTenant, .init(confirm: typed.trimmingCharacters(in: .whitespaces)))
            await store.signOut()
            dismiss()
        } catch {
            closeFailure = error.localizedDescription
        }
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "0"
        let build = info?["CFBundleVersion"] as? String ?? "0"
        return "\(short) (\(build))"
    }
}

struct ScopesView: View {
    let scopes: [String]

    var body: some View {
        List {
            Section {
                ForEach(scopes, id: \.self) { scope in
                    Text(scope).font(.callout.monospaced())
                }
            } footer: {
                Text("What this app may do on your xixo. masks granted these when you signed in.")
            }
        }
        .navigationTitle("Scopes")
    }
}
