import SwiftUI
import XixoKit

struct ResourcesView: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var resources: [Resource] = []
    @State private var administrator: Bool?
    @State private var loaded = false
    @State private var failure: String?
    @State private var showingArchived = false
    @State private var attaching = false
    @State private var requests: [LinkRequest] = []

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
                                       description: Text("Attach storage, an account, or a model server with the plus button."))
            }

            if !requests.isEmpty {
                Section("Asking to link up") {
                    ForEach(requests) { request in
                        NavigationLink {
                            LinkRequestView(connection: connection, request: request) { await load() }
                        } label: {
                            LabeledContent(request.hostname, value: request.code)
                        }
                    }
                }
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

            if administrator == false {
                AdministratorSection(about: "Administrators can link machines, and change the places everyone shares.", reload: load)
            }
        }
        .overlay { if !loaded && failure == nil { ProgressView() } }
        .navigationTitle("Resources")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { attaching = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Attach a resource")
                    .disabled(!loaded)
            }
        }
        .sheet(isPresented: $attaching) {
            AttachView(connection: connection, administrator: administrator == true, machines: linked) { await load() }
        }
        .refreshable { await load() }
        .task { await load() }
    }

    private var linked: [Resource] { resources.filter { $0.isMachine && !$0.archived } }

    private func link(_ resource: Resource) -> some View {
        NavigationLink {
            ResourceDetail(connection: connection, resource: resource, administrator: administrator == true, machines: linked) { changed in
                replace(changed)
            } deleted: {
                resources.removeAll { $0.id == resource.id }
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
            if result.administrator {
                requests = try await connection.run(Operations.linkRequests, Empty()).linkRequests.filter(\.waiting)
            }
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
        return symbol(forType: resource.type)
    }

    static func symbol(forType type: String) -> String {
        switch type {
        case "filesystem": return "folder"
        case "database": return "internaldrive"
        case "s3", "webdav": return "externaldrive.connected.to.line.below"
        case "openai-compatible": return "brain"
        case "web", "curl": return "globe"
        case "rss": return "dot.radiowaves.up.forward"
        case "search": return "magnifyingglass"
        case "weather": return "cloud.sun"
        case "places": return "mappin.and.ellipse"
        case "musicbrainz": return "music.note"
        case "caldav": return "calendar"
        case "carddav": return "person.crop.circle"
        case "mcp": return "puzzlepiece.extension"
        case "git", "repository": return "arrow.triangle.branch"
        case "imap": return "envelope"
        case "github": return "chevron.left.forwardslash.chevron.right"
        case "slack": return "number"
        case "notion", "oauth-google", "microsoft-graph": return "doc.on.doc"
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
    let machines: [Resource]
    let changed: (Resource) -> Void
    let deleted: () -> Void

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var changing = false
    @State private var confirmingDelete = false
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
                if resource.defaultLargeFiles { LabeledContent("Big files land here", value: "Yes") }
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
                    if resource.syncable && resource.manageable && !resource.archived {
                        Picker("Sync", selection: schedule) {
                            ForEach(intervals, id: \.self) { Text(Self.every($0)).tag($0) }
                        }
                        .disabled(working != nil)
                    }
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

            if administrator && resource.sharedFolder && !resource.archived {
                Section {
                    Toggle("Take files", isOn: folder(resource.movable, "writable", Operations.setFolderWritable))
                    if !resource.personal {
                        Toggle("Show to everyone", isOn: folder(!resource.forOperators, "everyone", Operations.setFolderForEveryone))
                    }
                } header: {
                    Text("Sharing")
                } footer: {
                    Text("Take files lets xixo save and move files into this folder. It changes once the machine connects again.")
                }
                .disabled(working != nil)
            }

            if administrator || resource.manageable {
                Section {
                    if resource.needsConnect, let connect = resource.connectUrl {
                        Button("Connect it") {
                            Task { openURL(await connection.signedIn(at: connect)) }
                        }
                    }
                    if resource.manageable && resource.changeable && !resource.archived {
                        Button("Change") { changing = true }
                            .disabled(working != nil)
                    }
                    if resource.syncable && !resource.isMachine {
                        action("Sync now", key: "sync", disabled: resource.syncing) {
                            try await connection.run(Operations.syncResource, .init(id: resource.id)).resource
                        }
                    }
                    action("Check it answers", key: "check", disabled: resource.checking) {
                        try await connection.run(Operations.checkResource, .init(id: resource.id)).resource
                    }
                    if administrator && !resource.defaultStorage && resource.stores {
                        action("Make it the default storage", key: "storage") {
                            try await connection.run(Operations.setDefaultStorage, .init(id: resource.id)).resource
                        }
                    }
                    if administrator && !resource.defaultLargeFiles && resource.stores {
                        action("Send big files here", key: "large") {
                            try await connection.run(Operations.setDefaultLargeFiles, .init(id: resource.id)).resource
                        }
                    }
                    if administrator && !resource.defaultInference && resource.infers {
                        action("Use it for models by default", key: "inference") {
                            try await connection.run(Operations.setDefaultInference, .init(id: resource.id)).resource
                        }
                    }
                } footer: {
                    if let failure {
                        Text(failure).foregroundStyle(.red)
                    }
                }

                if resource.manageable {
                    Section {
                        if resource.archived {
                            action("Bring it back", key: "archive") {
                                try await connection.run(Operations.archiveResource, .init(id: resource.id, archived: false)).resource
                            }
                            Button("Delete", role: .destructive) { confirmingDelete = true }
                                .confirmationDialog("Delete \(resource.shown)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                                    Button("Delete", role: .destructive) { Task { await delete() } }
                                } message: {
                                    Text("This cannot be undone.")
                                }
                                .disabled(working != nil)
                        } else {
                            Button("Archive", role: .destructive) { confirmingArchive = true }
                                .confirmationDialog("Archive \(resource.shown)?", isPresented: $confirmingArchive, titleVisibility: .visible) {
                                    Button("Archive", role: .destructive) {
                                        Task { await run("archive") { try await connection.run(Operations.archiveResource, .init(id: resource.id, archived: true)).resource } }
                                    }
                                }
                                .disabled(working != nil)
                        }
                    } footer: {
                        Text(resource.archived
                            ? "Deleting removes it from xixo, with the items found only there. The files themselves are not touched."
                            : "Archiving hides it and stops syncing. What xixo already read from it stays in xixo until you delete it.")
                    }
                }
            }
        }
        .navigationTitle(resource.shown)
        .inlineTitle()
        .sheet(isPresented: $changing) {
            ChangeView(connection: connection, resource: resource, administrator: administrator, machines: machines) { held in
                resource = held
                changed(held)
            }
        }
    }

    private var intervals: [Int] {
        let usual = [0, 900, 3600, 21600, 86400]
        guard let held = resource.syncInterval, !usual.contains(held) else { return usual }
        return (usual + [held]).sorted()
    }

    static func every(_ seconds: Int) -> String {
        switch seconds {
        case 0: "Only when asked"
        case 3600: "Every hour"
        case 86400: "Every day"
        case let long where long % 3600 == 0: "Every \(long / 3600) hours"
        case let short: "Every \(max(1, short / 60)) minutes"
        }
    }

    private var schedule: Binding<Int> {
        Binding(get: { resource.syncInterval ?? 0 }, set: { chosen in
            Task {
                await run("schedule") {
                    try await connection.run(Operations.setSyncInterval, .init(id: resource.id, seconds: chosen == 0 ? nil : chosen)).resource
                }
            }
        })
    }

    private func folder(_ on: Bool, _ key: String,
                        _ operation: XixoKit.Operation<Operations.FolderVariables, Operations.ResourceResult>) -> Binding<Bool> {
        Binding(get: { on }, set: { wanted in
            Task { await run(key) { try await connection.run(operation, .init(id: resource.id, on: wanted)).resource } }
        })
    }

    private func delete() async {
        working = "delete"
        failure = nil
        defer { working = nil }

        do {
            _ = try await connection.run(Operations.deleteResource, .init(id: resource.id))
            deleted()
            dismiss()
        } catch {
            failure = store.failed(error)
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
        case "openai-compatible": "Model server"
        case "musicbrainz": "Music details"
        case "imap": "Mailbox"
        case "web": "Web page"
        case "rss": "Feed"
        case "github": "GitHub"
        case "slack": "Slack"
        case "notion": "Notion"
        case "oauth-google": "Google"
        case "microsoft-graph": "Microsoft"
        case "machine": "Machine"
        default: type.replacingOccurrences(of: "-", with: " ").capitalized
        }
    }
}
