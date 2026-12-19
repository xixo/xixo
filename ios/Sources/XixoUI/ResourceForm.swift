import SwiftUI
import XixoKit

struct AttachView: View {
    let connection: Connection
    let administrator: Bool
    let machines: [Resource]
    let attached: () async -> Void

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var kinds: [ResourceKind] = []
    @State private var failure: String?
    @State private var find = ""

    private var shown: [ResourceKind] {
        let said = find.trimmingCharacters(in: .whitespacesAndNewlines)
        return kinds
            .filter { $0.type != "machine" }
            .filter { said.isEmpty || "\($0.label) \($0.blurb)".localizedCaseInsensitiveContains(said) }
            .sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            List {
                if let failure { Text(failure).foregroundStyle(.red) }
                ForEach(shown) { kind in
                    NavigationLink {
                        ResourceForm(connection: connection, kind: kind, administrator: administrator, machines: machines) { _ in
                            await attached()
                            dismiss()
                        }
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(kind.label)
                                Text(kind.blurb).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                        } icon: {
                            Image(systemName: ResourceRow.symbol(forType: kind.type))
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
            .navigationTitle("Attach a resource")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .task {
                do {
                    kinds = try await connection.run(Operations.resourceKinds, Empty()).resourceTypes
                } catch is CancellationError {
                } catch {
                    failure = store.failed(error)
                }
            }
        }
    }
}

struct ResourceForm: View {
    let connection: Connection
    let kind: ResourceKind
    let administrator: Bool
    let machines: [Resource]
    var editing: Resource?
    let done: (Resource) async -> Void

    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var key: String
    @State private var name: String
    @State private var typed: [String: SettingValue]
    @State private var everyone: Bool
    @State private var via: String
    @State private var working = false
    @State private var failure: String?
    @State private var silent: Resource?

    init(connection: Connection, kind: ResourceKind, administrator: Bool, machines: [Resource], editing: Resource? = nil,
         done: @escaping (Resource) async -> Void) {
        self.connection = connection
        self.kind = kind
        self.administrator = administrator
        self.machines = machines
        self.editing = editing
        self.done = done
        _key = State(initialValue: editing?.key ?? kind.type)
        _name = State(initialValue: editing?.name ?? "")
        _typed = State(initialValue: kind.seeded(from: editing))
        _everyone = State(initialValue: administrator && !kind.delegated)
        _via = State(initialValue: editing?.via ?? "")
    }

    private var kept: [String] { editing?.heldCredentials ?? [] }
    private var routed: Bool { kind.routable && (!machines.isEmpty || !via.isEmpty) }
    private var routes: [String] {
        let keys = machines.map(\.key)
        return via.isEmpty || keys.contains(via) ? keys : keys + [via]
    }
    private var ready: Bool {
        !key.trimmingCharacters(in: .whitespaces).isEmpty && kind.missing(typed, kept: kept).isEmpty
    }

    var body: some View {
        Form {
            Section {
                if editing == nil {
                    LabeledContent("Key") {
                        TextField("Key", text: $key).multilineTextAlignment(.trailing).plainTyping()
                    }
                }
                LabeledContent("Name") {
                    TextField(key, text: $name).multilineTextAlignment(.trailing)
                }
                if editing == nil && administrator {
                    Toggle("Everyone here can use it", isOn: $everyone)
                }
            } footer: {
                if editing == nil {
                    Text(kind.blurb + " The key cannot be changed later.")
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
                    input(field)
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
        .navigationTitle(editing.map { "Change \($0.shown)" } ?? kind.label)
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if working {
                    ProgressView()
                } else {
                    Button(editing == nil ? "Attach" : "Save") { Task { await save() } }
                        .disabled(!ready)
                }
            }
        }
        .alert(editing == nil ? "Attached, but it did not answer" : "Saved, but it did not answer",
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

    private func text(_ field: ResourceKind.Field) -> Binding<String> {
        Binding(get: { typed[field.name]?.text ?? "" }, set: { typed[field.name] = .text($0) })
    }

    @ViewBuilder
    private func input(_ field: ResourceKind.Field) -> some View {
        let prompt = kept.contains(field.name) ? "Saved" : (field.placeholder ?? field.label)

        if field.kind == "boolean" {
            Toggle(field.label, isOn: Binding(get: { typed[field.name] == .flag(true) }, set: { typed[field.name] = .flag($0) }))
        } else if field.kind == "choice" {
            Picker(field.label, selection: text(field)) {
                if typed[field.name]?.isBlank != false { Text("Choose").tag("") }
                ForEach(field.options ?? [], id: \.value) { Text($0.label).tag($0.value) }
            }
        } else if field.secret {
            SecureField(prompt, text: text(field)).plainTyping()
        } else if field.manyLines {
            TextField(prompt, text: text(field), axis: .vertical).lineLimit(2...8).plainTyping()
        } else {
            TextField(prompt, text: text(field)).plainTyping(url: field.name.contains("url") || field.name == "endpoint")
        }
    }

    private func save() async {
        working = true
        failure = nil
        defer { working = false }

        let called = name.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            if let editing {
                let held = try await connection.run(Operations.updateResource, .init(
                    id: editing.id, name: called.isEmpty ? nil : called, settings: kind.answers(typed), via: routed ? via : nil
                )).updateResource
                if held.checkError == nil { await done(held.resource) } else { silent = held.resource }
                return
            }

            let held = try await connection.run(Operations.attachResource, .init(
                type: kind.type, key: key.trimmingCharacters(in: .whitespaces), name: called.isEmpty ? nil : called,
                settings: kind.answers(typed), personal: !everyone, via: via.isEmpty ? nil : via
            )).attachResource

            if let connect = held.connectUrl {
                openURL(await connection.signedIn(at: connect))
                await done(held.resource)
            } else if held.checkError == nil {
                await done(held.resource)
            } else {
                silent = held.resource
            }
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
                    ResourceForm(connection: connection, kind: kind, administrator: administrator, machines: machines, editing: resource) { held in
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
                    kind = try await connection.run(Operations.resourceKinds, Empty()).resourceTypes.first { $0.type == resource.type }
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
                    Task { await decide { _ = try await connection.run(Operations.approveLink, .init(id: request.id, off: off.sorted())) } }
                }
                Button("Deny", role: .destructive) {
                    Task { await decide { _ = try await connection.run(Operations.denyLink, .init(id: request.id)) } }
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
