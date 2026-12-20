import MasksUI
import SwiftUI
import XixoKit

struct ServerSettingsView: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var settings: [Setting] = []
    @State private var build: ServerBuild?
    @State private var administrator = false
    @State private var loaded = false
    @State private var failure: String?
    @State private var needsPermission = false
    @State private var refused: String?
    @State private var saving: Set<String> = []
    @AppStorage("catalogGrid") private var grid = false

    private static let levels: [(key: String, title: String, footer: String)] = [
        ("personal", "Just you", "These follow you to every device you sign in on."),
        ("shared", "Everyone on this xixo", "An administrator sets these for everyone."),
        ("server", "This server", "Only an administrator sees these."),
    ]

    var body: some View {
        Form {
            if let failure {
                Section { Text(failure).foregroundStyle(.red) }
            }

            ForEach(Self.levels, id: \.key) { level in
                let shown = settings.filter { $0.level == level.key }
                if !shown.isEmpty {
                    Section {
                        ForEach(shown) { setting in
                            SettingRow(setting: setting, saving: saving.contains(setting.key)) { value in
                                await save(setting, value)
                            }
                        }
                    } header: {
                        Text(level.title)
                    } footer: {
                        Text(level.footer)
                    }
                }
            }

            if let build {
                buildSection(build)
            }

            if loaded && !settings.isEmpty && !administrator {
                AdministratorSection(about: "Administrators can change the settings for everyone and for this server.", reload: load)
            }
        }
        .overlay {
            if needsPermission {
                ContentUnavailableView {
                    Label("Allow settings", systemImage: "gearshape")
                } description: {
                    Text(refused ?? "This app does not have permission to read or change settings yet. You stay signed in.")
                } actions: {
                    PermissionButton("Allow settings", scopes: SignIn.settingsScopes, reason: "Let this app read and change settings",
                                     refusal: "This account cannot have that permission. Ask an administrator of this xixo.",
                                     store: store.masks, failure: $refused, gained: load)
                        .buttonStyle(.borderedProminent)
                }
            } else if !loaded && failure == nil {
                ProgressView()
            }
        }
        .navigationTitle("Settings")
        .refreshable { await load() }
        .task { await load() }
    }

    @ViewBuilder
    private func buildSection(_ build: ServerBuild) -> some View {
        Section {
            if let version = build.version {
                LabeledContent("xixo", value: version)
            }
            if let note = build.migrationNote {
                Text(note).font(.footnote).foregroundStyle(.orange)
            }
            if let checked = build.checkedAfterUpdate {
                if checked.finishedAt == nil {
                    LabeledContent("Checks", value: "Running")
                } else if checked.failed.isEmpty {
                    LabeledContent("Checks", value: "All passed")
                } else {
                    ForEach(checked.failed) { check in
                        Text(check.says).font(.footnote).foregroundStyle(.orange)
                    }
                }
            }
        } header: {
            Text("This server's build")
        } footer: {
            Text("Whoever runs this server chooses when it takes a new build.")
        }
    }

    private func save(_ setting: Setting, _ value: String) async {
        saving.insert(setting.key)
        defer { saving.remove(setting.key) }

        do {
            let saved = try await connection.run(Operations.setSetting, .init(key: setting.key, value: value)).setSetting.setting
            if let at = settings.firstIndex(where: { $0.key == saved.key }) { settings[at] = saved }
            if let shown = saved.showsGrid { grid = shown }
            failure = nil
        } catch {
            failure = store.failed(error)
        }
    }

    private func load() async {
        if await !connection.account().scopes.contains("xixo:settings:read") {
            needsPermission = true
            loaded = true
            return
        }
        needsPermission = false

        do {
            let result = try await connection.run(Operations.settings)
            settings = result.settings
            administrator = result.administrator
            failure = nil
        } catch is CancellationError {
        } catch {
            failure = store.failed(error)
        }
        loaded = true

        if administrator {
            build = try? await connection.run(Operations.serverBuild).serverBuild
        }
    }
}

struct SettingRow: View {
    let setting: Setting
    let saving: Bool
    let save: (String) async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Picker(setting.label, selection: Binding(get: { setting.chosen }, set: { value in Task { await save(value) } })) {
                    ForEach(setting.allowed, id: \.self) { option in
                        Text(setting.shown(option)).tag(option)
                    }
                }
                .disabled(saving)
                if saving { ProgressView().controlSize(.small) }
            }
            if let note = setting.note, !note.isEmpty {
                Text(note).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
