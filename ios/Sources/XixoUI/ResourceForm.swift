import SwiftUI
import XixoKit

struct AttachView: View {
    let connection: Connection
    let administrator: Bool
    let machines: [Resource]
    let held: [Resource]
    let linkUp: LinkUp?
    let attached: () async -> Void

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var kinds: [ResourceKind] = []
    @State private var failure: String?
    @State private var find = ""

    private static let groups: [(name: String, types: [String])] = [
        ("Where your files live", ["s3", "webdav", "filesystem", "oauth-google", "microsoft-graph"]),
        ("The web", ["search", "curl", "web", "rss", "weather", "places", "musicbrainz", "video-details"]),
        ("Mail, calendars and contacts", ["imap", "caldav", "carddav"]),
        ("Models and tools", ["openai-compatible", "mcp", "feedback"]),
        ("Where you work", ["github", "notion", "slack", "git", "repository"]),
    ]

    private var said: String { find.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var shown: [ResourceKind] {
        kinds
            .filter { $0.type != "machine" }
            .filter { said.isEmpty || "\($0.label) \($0.blurb)".localizedCaseInsensitiveContains(said) }
    }

    private var sections: [(name: String, kinds: [ResourceKind])] {
        let placed = Set(Self.groups.flatMap(\.types))
        let named = Self.groups.map { group in
            (name: group.name, kinds: group.types.compactMap { type in shown.first { $0.type == type } })
        }
        return (named + [(name: "Everything else", kinds: shown.filter { !placed.contains($0.type) })]).filter { !$0.kinds.isEmpty }
    }

    private func added(_ kind: ResourceKind) -> Int {
        held.count { $0.type == kind.type }
    }

    var body: some View {
        NavigationStack {
            List {
                if let failure { Text(failure).foregroundStyle(.red) }
                if let linkUp, said.isEmpty, !kinds.isEmpty {
                    Section {
                        NavigationLink {
                            LinkUpView(connection: connection, linkUp: linkUp, changed: attached)
                        } label: {
                            row("Link up a machine", about: "Share folders and models from a Mac or a Linux computer.", symbol: "desktopcomputer")
                        }
                    }
                }
                ForEach(sections, id: \.name) { section in
                    Section(section.name) {
                        ForEach(section.kinds) { kind in
                            let count = added(kind)
                            if count > 0 && kind.onlyOnce {
                                row(kind.label, about: kind.gist, symbol: ResourceRow.symbol(forType: kind.type), added: count)
                            } else {
                                NavigationLink {
                                    AddSteps(connection: connection, kind: kind, administrator: administrator, machines: machines,
                                             taken: held.filter { $0.type == kind.type }.map(\.key), added: attached) { dismiss() }
                                } label: {
                                    row(kind.label, about: kind.gist, symbol: ResourceRow.symbol(forType: kind.type), added: count)
                                }
                            }
                        }
                    }
                }
            }
            .overlay {
                if kinds.isEmpty && failure == nil {
                    ProgressView()
                } else if shown.isEmpty && !find.isEmpty {
                    ContentUnavailableView.search(text: find)
                }
            }
            .searchable(text: $find, prompt: "Find a kind of resource")
            .navigationTitle("Add a resource")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .task {
                do {
                    kinds = try await connection.resourceKinds()
                } catch is CancellationError {
                } catch {
                    failure = store.failed(error)
                }
            }
        }
    }

    private func row(_ name: String, about: String, symbol: String, added: Int = 0) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                Text(about).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            if added > 0 {
                Label(added == 1 ? "Added" : "\(added) added", systemImage: "checkmark")
                    .labelStyle(.titleAndIcon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
                    .fixedSize()
            }
        }
    }
}

struct AddResource: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var found: Operations.ResourcesResult?
    @State private var failure: String?

    private var held: [Resource] { found?.resources.filter { !$0.archived } ?? [] }

    var body: some View {
        Group {
            if let found {
                AttachView(connection: connection, administrator: found.administrator, machines: held.filter(\.isMachine),
                           held: held, linkUp: found.linkUp) { await load() }
            } else {
                NavigationStack {
                    Group {
                        if let failure {
                            ContentUnavailableView("Resources did not load", systemImage: "exclamationmark.triangle", description: Text(failure))
                        } else {
                            ProgressView()
                        }
                    }
                    .navigationTitle("Add a resource")
                    .inlineTitle()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    }
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        do {
            found = try await connection.run(Operations.resources, .init())
        } catch is CancellationError {
        } catch {
            failure = store.failed(error)
        }
    }
}

struct LinkUpView: View {
    let connection: Connection
    let linkUp: LinkUp
    let changed: () async -> Void

    @State private var system: String
    @State private var folders: String
    @State private var copied = false
    @State private var requests: [LinkRequest] = []

    init(connection: Connection, linkUp: LinkUp, changed: @escaping () async -> Void) {
        self.connection = connection
        self.linkUp = linkUp
        self.changed = changed
        let first = linkUp.offered.first ?? "linux"
        _system = State(initialValue: first)
        _folders = State(initialValue: LinkUp.folders(for: first))
    }

    private var command: String { linkUp.command(sharing: folders) }

    var body: some View {
        Form {
            if linkUp.offered.isEmpty {
                Text("This xixo has no xixo link to install. The server image adds it.")
            } else {
                Section {
                    if linkUp.offered.count > 1 {
                        Picker("System", selection: $system) {
                            ForEach(linkUp.offered, id: \.self) { Text(LinkUp.names[$0] ?? $0).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    Text(command)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                    Button(copied ? "Copied" : "Copy command", systemImage: copied ? "checkmark" : "doc.on.doc") {
                        Clipboard.copy(command)
                        copied = true
                    }
                    ShareLink(item: command) { Label("Send command", systemImage: "square.and.arrow.up") }
                } header: {
                    Text("Run this on the machine")
                } footer: {
                    Text("Paste it into Terminal on the machine. Then approve it here.")
                }

                Section {
                    TextField(system == "darwin" ? "~/Documents" : "/srv/media", text: $folders, axis: .vertical)
                        .font(.callout.monospaced())
                        .plainTyping()
                } header: {
                    Text("Folders it shares")
                } footer: {
                    Text("Separate folders with spaces. End one with :rw to let xixo save files in it.")
                }

                if system == "darwin" {
                    Section {
                        Toggle("Keep my Voice Memos", isOn: Binding(
                            get: { LinkUp.keepsVoiceMemos(folders) }, set: { folders = LinkUp.voiceMemos($0, in: folders) }
                        ))
                    } footer: {
                        Text("Shares the Voice Memos app's recordings on this Mac, with iPhone memos when iCloud syncs them. macOS asks for Full Disk Access.")
                    }

                    Section {
                        Toggle("Keep my Messages", isOn: Binding(
                            get: { LinkUp.keeps(LinkUp.keepMessages, in: folders) }, set: { folders = LinkUp.keep(LinkUp.keepMessages, $0, in: folders) }
                        ))
                        Toggle("Keep my call history", isOn: Binding(
                            get: { LinkUp.keeps(LinkUp.keepCalls, in: folders) }, set: { folders = LinkUp.keep(LinkUp.keepCalls, $0, in: folders) }
                        ))
                    } footer: {
                        Text("Keeps the Messages app's conversations and the list of calls on this Mac, with iPhone texts when iCloud syncs them. Only you see them. macOS asks for Full Disk Access.")
                    }
                }
            }

            Section("Machines asking") {
                if requests.isEmpty {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Waiting for a machine to ask.").foregroundStyle(.secondary)
                    }
                }
                ForEach(requests) { request in
                    if request.waiting {
                        NavigationLink {
                            LinkRequestView(connection: connection, request: request) {
                                await load()
                                await changed()
                            }
                        } label: {
                            LabeledContent(request.hostname, value: request.code)
                        }
                    } else {
                        LabeledContent(request.hostname, value: Self.state(of: request))
                    }
                }
            }
        }
        .navigationTitle("Link up a machine")
        .inlineTitle()
        .onChange(of: system) { _, chosen in folders = LinkUp.folders(for: chosen) }
        .onChange(of: command) { copied = false }
        .onChange(of: requests.filter(\.connected).map(\.id)) { Task { await changed() } }
        .task {
            while !Task.isCancelled {
                await load()
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private static func state(of request: LinkRequest) -> String {
        if request.connected { return "Connected" }
        return request.status == "denied" ? "Denied" : "Approved, connecting"
    }

    private func load() async {
        if let found = try? await connection.run(Operations.linkRequests, Empty()).linkRequests { requests = found }
    }
}

struct ResourceForm: View {
    let connection: Connection
    let kind: ResourceKind
    let machines: [Resource]
    let editing: Resource
    let done: (Resource) async -> Void

    @Environment(Store.self) private var store
    @State private var name: String
    @State private var typed: [String: SettingValue]
    @State private var via: String
    @State private var working = false
    @State private var failure: String?
    @State private var silent: Resource?

    init(connection: Connection, kind: ResourceKind, machines: [Resource], editing: Resource, done: @escaping (Resource) async -> Void) {
        self.connection = connection
        self.kind = kind
        self.machines = machines
        self.editing = editing
        self.done = done
        _name = State(initialValue: editing.name ?? "")
        _typed = State(initialValue: kind.seeded(from: editing))
        _via = State(initialValue: editing.via ?? "")
    }

    private var kept: [String] { editing.heldCredentials }
    private var routed: Bool { kind.routable && (!machines.isEmpty || !via.isEmpty) }
    private var routes: [String] {
        let keys = machines.map(\.key)
        return via.isEmpty || keys.contains(via) ? keys : keys + [via]
    }
    private var ready: Bool {
        kind.missing(typed, kept: kept).isEmpty
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Name") {
                    TextField(editing.key, text: $name).multilineTextAlignment(.trailing)
                }
            }

            if routed {
                Section {
                    Picker("Reached through", selection: $via) {
                        Text("Directly").tag("")
                        ForEach(routes, id: \.self) { Text($0).tag($0) }
                    }
                }
            }

            ForEach(kind.asked(typed)) { field in
                Section {
                    SettingInput(field: field, saved: kept.contains(field.name), value: $typed[field.name])
                } header: {
                    if field.kind != "boolean" && field.kind != "choice" {
                        Text(field.required ? "\(field.label) (required)" : field.label)
                    }
                } footer: {
                    if let help = help(for: field) { Text(help) }
                }
            }

            if let failure {
                Section { Text(failure).foregroundStyle(.red) }
            }
        }
        .navigationTitle("Change \(editing.shown)")
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if working {
                    ProgressView()
                } else {
                    Button("Save") { Task { await save() } }
                        .disabled(!ready)
                }
            }
        }
        .alert("Saved, but it did not answer",
               isPresented: Binding(get: { silent != nil }, set: { if !$0 { silent = nil } }), presenting: silent) { resource in
            Button("OK") { Task { await done(resource) } }
        } message: { resource in
            Text(resource.checkError.map(Resource.plain) ?? "Check its address and sign-in details.")
        }
    }

    private func help(for field: ResourceKind.Field) -> String? {
        let held = kept.contains(field.name) ? "Something is saved. Leave this empty to keep it." : nil
        let said = [field.help, held].compactMap { $0 }.joined(separator: " ")
        return said.isEmpty ? nil : said
    }

    private func save() async {
        working = true
        failure = nil
        defer { working = false }

        let called = name.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            let held = try await connection.run(Operations.updateResource, .init(
                id: editing.id, name: called.isEmpty ? nil : called, settings: kind.answers(typed), via: routed ? via : nil
            )).updateResource
            if held.checkError == nil { await done(held.resource) } else { silent = held.resource }
        } catch {
            failure = store.failed(error)
        }
    }
}

struct ChangeView: View {
    let connection: Connection
    let resource: Resource
    let administrator: Bool
    let machines: [Resource]
    let changed: (Resource) -> Void

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var kind: ResourceKind?
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            Group {
                if let kind {
                    ResourceForm(connection: connection, kind: kind, machines: machines, editing: resource) { held in
                        changed(held)
                        dismiss()
                    }
                } else if let failure {
                    ContentUnavailableView("Could not load the form", systemImage: "exclamationmark.triangle", description: Text(failure))
                } else {
                    ProgressView()
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .task {
                do {
                    kind = try await connection.resourceKinds().first { $0.type == resource.type }
                    if kind == nil { failure = "This kind of resource cannot be changed here." }
                } catch is CancellationError {
                } catch {
                    failure = store.failed(error)
                }
            }
        }
    }
}

struct LinkRequestView: View {
    let connection: Connection
    let request: LinkRequest
    let decided: () async -> Void

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var off: Set<String> = []
    @State private var working = false
    @State private var failure: String?

    var body: some View {
        Form {
            Section {
                Text(request.code)
                    .font(.title.monospaced().weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            } footer: {
                Text("Approve only if the machine shows this same code.")
            }

            Section("Machine") {
                LabeledContent("Hostname", value: request.hostname)
                if let model = request.model { LabeledContent("Model", value: model) }
                if let system = request.system { LabeledContent("System", value: system) }
                if let user = request.user { LabeledContent("Runs as", value: user) }
                if let address = request.remoteIp { LabeledContent("Asked from", value: address) }
                if let like = request.namedLike {
                    Text("A machine named \(like) is already linked. Approving adds a second one.").font(.footnote).foregroundStyle(.orange)
                }
            }

            if !request.folders.isEmpty {
                Section("Shared folders") {
                    ForEach(request.folders, id: \.self) { folder in
                        LabeledContent(folder, value: request.writable.contains(folder) ? "Read and write" : "Read only").font(.callout)
                    }
                }
            }

            Section("What it will do") {
                ForEach(request.plan.filter { $0.on && $0.possible }) { line in
                    Toggle(isOn: Binding(get: { !off.contains(line.key) }, set: { if $0 { off.remove(line.key) } else { off.insert(line.key) } })) {
                        Text(line.says)
                        if let why = line.why { Text(why) }
                    }
                }
            }

            Section {
                Button("Approve") {
                    Task { await decide { _ = try await connection.run(Operations.approveLink, .init(id: request.id, off: off.sorted(), code: request.code)) } }
                }
                Button("Deny", role: .destructive) {
                    Task { await decide { _ = try await connection.run(Operations.denyLink, .init(id: request.id, code: request.code)) } }
                }
            } footer: {
                if let failure { Text(failure).foregroundStyle(.red) }
            }
            .disabled(working)
        }
        .navigationTitle(request.hostname)
        .inlineTitle()
    }

    private func decide(_ work: () async throws -> Void) async {
        working = true
        failure = nil
        defer { working = false }

        do {
            try await work()
            await decided()
            dismiss()
        } catch {
            failure = store.failed(error)
        }
    }
}
