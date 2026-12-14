import SwiftUI
import XixoKit

struct ServerSettingsView: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var settings: [Setting] = []
    @State private var updates: ServerUpdates?
    @State private var administrator = false
    @State private var loaded = false
    @State private var failure: String?
    @State private var signedInBeforeSettings = false
    @State private var saving: Set<String> = []
    @State private var requesting: String?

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

            if let updates {
                updatesSection(updates)
            }
        }
        .overlay {
            if signedInBeforeSettings {
                ContentUnavailableView {
                    Label("Sign in again to see settings", systemImage: "person.crop.circle.badge.exclamationmark")
                } description: {
                    Text("This sign-in is from before the app could read settings. Sign out, then sign in again.")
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
    private func updatesSection(_ updates: ServerUpdates) -> some View {
        Section {
            if let running = updates.running {
                LabeledContent("xixo", value: running)
            }
            if let channel = updates.channel {
                LabeledContent("Follows", value: channel == "main" ? "Every push to main" : "Releases")
            }
            LabeledContent("Updates", value: updates.manual == true ? "By hand" : updates.paused == true ? "Paused" : "Automatic")
            if let newest = updates.newest {
                LabeledContent("Waiting to install", value: String(newest.prefix(19)))
            }
            if let note = updates.migrationNote {
                Text(note).font(.footnote).foregroundStyle(.orange)
            }
            if updates.manual != true {
                if updates.paused == true {
                    request("Resume updates", action: "resume")
                } else {
                    request("Pause updates", action: "pause")
                }
                request("Check and update now", action: "update_now")
            }
        } header: {
            Text("Server updates")
        } footer: {
            if let checked = updates.checkedAt {
                Text("Last checked \(Self.when(checked)). A paused updater installs nothing until it is resumed.")
            } else {
                Text("A paused updater installs nothing until it is resumed.")
            }
        }

        if let events = updates.events, !events.isEmpty {
            Section("Recent updater activity") {
                ForEach(events.prefix(6)) { event in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.describe(event))
                            .font(.callout)
                        if let at = event.at {
                            Text(Self.when(at)).font(.footnote).foregroundStyle(.secondary)
                        }
                        if let error = event.error, !error.isEmpty {
                            Text(error).font(.footnote).foregroundStyle(.orange)
                        }
                    }
                }
            }
        }
    }

    private func request(_ title: String, action: String) -> some View {
        Button {
            Task {
                requesting = action
                defer { requesting = nil }
                do {
                    updates = try await connection.run(Operations.requestServerUpdate, .init(action: action)).requestServerUpdate.serverUpdates
                    failure = nil
                } catch {
                    failure = store.failed(error)
                }
            }
        } label: {
            HStack {
                Text(title)
                Spacer()
                if requesting == action { ProgressView() }
            }
        }
        .disabled(requesting != nil)
    }

    private func save(_ setting: Setting, _ value: String) async {
        saving.insert(setting.key)
        defer { saving.remove(setting.key) }

        do {
            let saved = try await connection.run(Operations.setSetting, .init(key: setting.key, value: value)).setSetting.setting
            if let at = settings.firstIndex(where: { $0.key == saved.key }) { settings[at] = saved }
            failure = nil
        } catch {
            failure = store.failed(error)
        }
    }

    private func load() async {
        if await !connection.account().scopes.contains("xixo:settings:read") {
            signedInBeforeSettings = true
            loaded = true
            return
        }

        do {
            let result = try await connection.run(Operations.settings)
            settings = result.settings
            updates = result.serverUpdates
            administrator = result.administrator
            failure = nil
        } catch is CancellationError {
        } catch {
            failure = store.failed(error)
        }
        loaded = true
    }

    static func when(_ stamp: String) -> String {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        guard let date = parser.date(from: stamp) ?? plain.date(from: stamp) else { return stamp }
        return date.formatted(.relative(presentation: .named))
    }

    static func describe(_ event: ServerUpdates.Event) -> String {
        let kind = event.kind.map { $0 == "xixo-link" ? "xixo link" : $0 }
        switch event.action {
        case "pull": return "Downloaded a new \(kind ?? "build")"
        case "swap": return event.error == nil ? "Updated \(kind ?? "xixo")" : "Could not update \(kind ?? "xixo")"
        case "rollback": return "Rolled \(kind ?? "xixo") back"
        case "pause": return "Paused" + (event.by.map { " by \($0)" } ?? "")
        case "resume": return "Resumed" + (event.by.map { " by \($0)" } ?? "")
        case "update_now": return "Asked to update now" + (event.by.map { " by \($0)" } ?? "")
        case "channel": return "Now follows \(event.channel ?? "another channel")"
        case "watch": return "An updated service failed while it was watched"
        case let other?: return other.replacingOccurrences(of: "_", with: " ").capitalized
        case nil: return "Updater activity"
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
