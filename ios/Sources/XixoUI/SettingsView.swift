import SwiftUI
import Masks
import XixoKit

struct SettingsView: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var account: Account?
    @State private var problems: Int?
    @State private var administrator: Bool?
    @State private var refused: String?
    @State private var confirming = false
    @AppStorage("catalogGrid") private var grid = false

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

                Section {
                    NavigationLink { ResourcesView(connection: connection) } label: {
                        Label("Resources", systemImage: "externaldrive.connected.to.line.below")
                    }
                    NavigationLink { ServerSettingsView(connection: connection) } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                    if let problems {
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
                    Section {
                        Button("Continue as an administrator") {
                            Task {
                                refused = await store.gain([SignIn.administratorScope], reason: "Continue as an administrator of this xixo")
                                await load()
                            }
                        }
                        .disabled(store.busy)
                    } footer: {
                        Text(refused ?? "Administrators can see the health of this xixo and change its settings. You stay signed in.")
                    }
                }

                Section {
                    Picker("Show items as", selection: $grid) {
                        Text("A list").tag(false)
                        Text("A grid").tag(true)
                    }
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
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                await load()
            }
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

    private func load() async {
        account = await connection.account()
        if let held = try? await connection.run(Operations.problemCount) {
            problems = held.open
            administrator = held.administrator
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
