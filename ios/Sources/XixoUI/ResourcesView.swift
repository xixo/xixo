import SwiftUI
import XixoKit

struct ResourcesView: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var resources: [Resource] = []
    @State private var administrator = false
    @State private var loaded = false
    @State private var failure: String?
    @State private var showingArchived = false

    private var machines: [Resource] { shown.filter(\.isMachine) }
    private var places: [Resource] { shown.filter { !$0.isMachine } }

    private var shown: [Resource] {
        resources
            .filter { showingArchived || !$0.archived }
            .sorted { $0.shown.localizedCaseInsensitiveCompare($1.shown) == .orderedAscending }
    }

    var body: some View {
        List {
            if let failure {
                Section { Text(failure).foregroundStyle(.red) }
            }

            if loaded && shown.isEmpty {
                ContentUnavailableView("Nothing connected yet", systemImage: "externaldrive.badge.plus",
                                       description: Text("Connect storage, a machine running xixo link, or a model server from xixo on a computer."))
            }

            if !machines.isEmpty {
                Section("Machines") {
                    ForEach(machines) { resource in
                        link(resource)
                    }
                }
            }

            if !places.isEmpty {
                Section("Storage and services") {
                    ForEach(places) { resource in
                        link(resource)
                    }
                }
            }

            if resources.contains(where: \.archived) {
                Section {
                    Toggle("Show archived", isOn: $showingArchived)
                }
            }
        }
        .overlay { if !loaded && failure == nil { ProgressView() } }
        .navigationTitle("Resources")
        .refreshable { await load() }
        .task { await load() }
    }

    private func link(_ resource: Resource) -> some View {
        NavigationLink {
            ResourceDetail(connection: connection, resource: resource, administrator: administrator) { changed in
                replace(changed)
            }
        } label: {
            ResourceRow(resource: resource)
        }
    }

    private func replace(_ changed: Resource) {
        if let at = resources.firstIndex(where: { $0.id == changed.id }) {
            resources[at] = changed
        } else {
            resources.append(changed)
        }
    }

    private func load() async {
        do {
            async let active = connection.run(Operations.resources, .init())
            async let archived = connection.run(Operations.resources, .init(archived: true))
            let result = try await active
            resources = result.resources + (try await archived).resources.filter { held in !result.resources.contains { $0.id == held.id } }
            administrator = result.administrator
            failure = nil
        } catch is CancellationError {
        } catch {
            failure = store.failed(error)
        }
        loaded = true
    }
}

struct ResourceRow: View {
    let resource: Resource

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: Self.symbol(for: resource))
                .font(.title3)
                .foregroundStyle(resource.trouble == nil ? Color.accentColor : .orange)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(resource.shown)
                    if resource.defaultStorage {
                        Text("Default").font(.caption2.weight(.semibold)).padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.quaternary, in: Capsule())
                    }
                }
                Text(Self.state(of: resource))
                    .font(.footnote)
                    .foregroundStyle(resource.trouble == nil ? Color.secondary : Color.orange)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            if resource.syncing || resource.checking {
                ProgressView().controlSize(.small)
            }
        }
        .opacity(resource.archived ? 0.5 : 1)
    }

    static func symbol(for resource: Resource) -> String {
        if let machine = resource.machine {
            switch machine.kind {
            case "laptop": return "laptopcomputer"
            case "server": return "server.rack"
            default: return "desktopcomputer"
            }
        }
        switch resource.type {
        case "filesystem": return "folder"
        case "database": return "internaldrive"
        case "s3", "webdav": return "externaldrive.connected.to.line.below"
        case "openai_compatible", "ollama": return "brain"
        case "web", "rss": return "globe"
        case "imap": return "envelope"
        case "github": return "chevron.left.forwardslash.chevron.right"
        case "slack": return "number"
        case "notion", "oauth_google", "microsoft_graph": return "doc.on.doc"
        default: return "shippingbox"
        }
    }

    static func state(of resource: Resource) -> String {
        if resource.archived { return "Archived" }
        if let trouble = resource.trouble { return trouble }
        if resource.syncing { return "Syncing now" }
        if resource.checking { return "Checking now" }
        if let machine = resource.machine {
            var parts = ["Connected"]
            if let version = machine.version { parts.append("xixo link \(version)") }
            if machine.current == false { parts.append("update waiting") }
            return parts.joined(separator: " · ")
        }
        var parts = [resource.itemsCount == 1 ? "1 item" : "\(resource.itemsCount.formatted()) items"]
        if let synced = resource.syncedAt {
            parts.append("synced \(synced.formatted(.relative(presentation: .named)))")
        } else if resource.syncable {
            parts.append("not synced yet")
        }
        return parts.joined(separator: " · ")
    }
}

struct ResourceDetail: View {
    let connection: Connection
    @State var resource: Resource
    let administrator: Bool
    let changed: (Resource) -> Void

    @Environment(Store.self) private var store
    @State private var working: String?
    @State private var failure: String?
    @State private var confirmingArchive = false

    var body: some View {
        Form {
            Section {
                LabeledContent("Type", value: Self.typeName(resource.type))
                LabeledContent("Key", value: resource.key)
                if !resource.isMachine {
                    LabeledContent("Items", value: resource.itemsCount.formatted())
                }
                LabeledContent("State", value: ResourceRow.state(of: resource))
                if resource.defaultStorage { LabeledContent("Default storage", value: "Yes") }
                if resource.defaultInference { LabeledContent("Default for models", value: "Yes") }
            }

            if let machine = resource.machine {
                Section("Machine") {
                    if let hostname = machine.hostname { LabeledContent("Hostname", value: hostname) }
                    if let model = machine.model { LabeledContent("Model", value: model) }
                    if let system = machine.system { LabeledContent("System", value: system) }
                    if let version = machine.version { LabeledContent("xixo link", value: version) }
                    if let release = machine.release, release != machine.version {
                        LabeledContent("xixo ships", value: release)
                    }
                    LabeledContent("Updates", value: machine.updates ? "On" : "Paused")
                    if let seen = machine.seenAt {
                        LabeledContent("Last seen", value: seen.formatted(.relative(presentation: .named)))
                    }
                }

                if !machine.folders.isEmpty {
                    Section("Shared folders") {
                        ForEach(machine.folders, id: \.self) { folder in
                            LabeledContent(folder, value: machine.writable.contains(folder) ? "Read and write" : "Read only")
                                .font(.callout)
                        }
                    }
                }
            }

            if !resource.isMachine {
                Section("Syncing") {
                    if let synced = resource.syncedAt {
                        LabeledContent("Last synced", value: synced.formatted(date: .abbreviated, time: .shortened))
                    }
                    if let next = resource.nextSyncAt {
                        LabeledContent("Next sync", value: next.formatted(.relative(presentation: .named)))
                    }
                    if let checked = resource.checkedAt {
                        LabeledContent("Last checked", value: checked.formatted(.relative(presentation: .named)))
                    }
                    if let error = resource.checkError, !error.isEmpty {
                        Text(Resource.plain(error)).font(.footnote).foregroundStyle(.orange)
                    }
                }
            }

            if administrator || resource.manageable {
                Section {
                    if resource.syncable && !resource.isMachine {
                        action("Sync now", key: "sync", disabled: resource.syncing) {
                            try await connection.run(Operations.syncResource, .init(id: resource.id)).resource
                        }
                    }
                    action("Check it answers", key: "check", disabled: resource.checking) {
                        try await connection.run(Operations.checkResource, .init(id: resource.id)).resource
                    }
                    if administrator && !resource.defaultStorage && !resource.isMachine && resource.type != "openai_compatible" {
                        action("Make it the default storage", key: "storage") {
                            try await connection.run(Operations.setDefaultStorage, .init(id: resource.id)).resource
                        }
                    }
                    if administrator && !resource.defaultInference && resource.type == "openai_compatible" {
                        action("Use it for models by default", key: "inference") {
                            try await connection.run(Operations.setDefaultInference, .init(id: resource.id)).resource
                        }
                    }
                } footer: {
                    if let failure {
                        Text(failure).foregroundStyle(.red)
                    }
                }

                if administrator && !resource.isMachine {
                    Section {
                        if resource.archived {
                            action("Bring it back", key: "archive") {
                                try await connection.run(Operations.archiveResource, .init(id: resource.id, archived: false)).resource
                            }
                        } else {
                            Button("Archive", role: .destructive) { confirmingArchive = true }
                                .disabled(working != nil)
                        }
                    } footer: {
                        Text("Archiving hides it and stops syncing. What it indexed stays in the catalog until it is deleted from xixo on a computer.")
                    }
                }
            }
        }
        .navigationTitle(resource.shown)
        .inlineTitle()
        .confirmationDialog("Archive \(resource.shown)?", isPresented: $confirmingArchive, titleVisibility: .visible) {
            Button("Archive", role: .destructive) {
                Task { await run("archive") { try await connection.run(Operations.archiveResource, .init(id: resource.id, archived: true)).resource } }
            }
        }
    }

    private func action(_ title: String, key: String, disabled: Bool = false, _ work: @escaping () async throws -> Resource) -> some View {
        Button {
            Task { await run(key, work) }
        } label: {
            HStack {
                Text(title)
                Spacer()
                if working == key { ProgressView() }
            }
        }
        .disabled(working != nil || disabled)
    }

    private func run(_ key: String, _ work: () async throws -> Resource) async {
        working = key
        failure = nil
        defer { working = nil }

        do {
            resource = try await work()
            changed(resource)
        } catch {
            failure = store.failed(error)
        }
    }

    static func typeName(_ type: String) -> String {
        switch type {
        case "filesystem": "Folder on a machine"
        case "database": "xixo's own storage"
        case "s3": "S3 bucket"
        case "webdav": "WebDAV"
        case "openai_compatible": "Model server"
        case "imap": "Mailbox"
        case "web": "Web page"
        case "rss": "Feed"
        case "github": "GitHub"
        case "slack": "Slack"
        case "notion": "Notion"
        case "oauth_google": "Google"
        case "microsoft_graph": "Microsoft"
        case "machine": "Machine"
        default: type.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}
