import SwiftUI
import XixoKit

@MainActor @Observable
final class Adding {
    let connection: Connection
    let kind: ResourceKind
    let administrator: Bool
    let machines: [Resource]
    let taken: [String]
    let added: () async -> Void
    let close: () -> Void

    var key = ""
    var name = ""
    var typed: [String: SettingValue]
    var everyone: Bool
    var via: String
    var working = false
    var failure: String?
    var trouble: String?
    private(set) var made: Resource?

    init(connection: Connection, kind: ResourceKind, administrator: Bool, machines: [Resource], taken: [String],
         added: @escaping () async -> Void, close: @escaping () -> Void) {
        self.connection = connection
        self.kind = kind
        self.administrator = administrator
        self.machines = machines.sorted { Self.rank($0) > Self.rank($1) }
        self.taken = taken
        self.added = added
        self.close = close
        typed = kind.seeded()
        everyone = administrator && !kind.delegated
        via = kind.isFolder ? self.machines.first?.key ?? "" : ""
    }

    private static func rank(_ machine: Resource) -> Int {
        machine.machine?.connected != true ? 0 : machine.key == ResourceGroup.local ? 2 : 1
    }

    var steps: [ResourceKind.Step] { kind.steps(typed, machines: machines.count) }
    var connects: Bool { kind.delegated || typed["auth"]?.text == "masks" }

    func add(store: Store, open: OpenURLAction) async {
        working = true
        failure = nil
        defer { working = false }

        let called = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let given = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let picked = given.isEmpty ? kind.freeKey(besides: taken) : given

        do {
            if let made {
                let held = try await connection.run(Operations.updateResource, .init(
                    id: made.id, name: called.isEmpty ? nil : called, settings: kind.answers(typed), via: kind.routable ? via : nil
                )).updateResource
                await settle(held.resource, checkError: held.checkError)
                return
            }

            let held = try await connection.run(Operations.attachResource(keyed: picked != nil), .init(
                type: kind.type, key: picked, name: called.isEmpty ? nil : called,
                settings: kind.answers(typed), personal: !everyone, via: via.isEmpty ? nil : via
            )).attachResource

            if let connect = held.connectUrl {
                open(await connection.signedIn(at: connect))
                await settle(held.resource, checkError: nil)
            } else {
                await settle(held.resource, checkError: held.checkError)
            }
        } catch {
            failure = store.failed(error)
        }
    }

    private func settle(_ resource: Resource, checkError: String?) async {
        made = resource
        trouble = checkError.map(Resource.plain)
        await added()
        if checkError == nil { close() }
    }
}

struct AddSteps: View {
    @State private var adding: Adding

    init(connection: Connection, kind: ResourceKind, administrator: Bool, machines: [Resource], taken: [String],
         added: @escaping () async -> Void, close: @escaping () -> Void) {
        _adding = State(initialValue: Adding(connection: connection, kind: kind, administrator: administrator,
                                             machines: machines, taken: taken, added: added, close: close))
    }

    var body: some View {
        AddStep(adding: adding, at: 0)
    }
}

struct AddStep: View {
    @Bindable var adding: Adding
    let at: Int

    @Environment(Store.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var onward = false
    @State private var folders: [String] = []
    @State private var looking = false
    @FocusState private var typing: Bool

    private var kind: ResourceKind { adding.kind }
    private var steps: [ResourceKind.Step] { adding.steps }
    private var step: ResourceKind.Step { steps[min(at, steps.count - 1)] }
    private var field: ResourceKind.Field? {
        if case .field(let name) = step { kind.fields.first { $0.name == name } } else { nil }
    }
    private var picksFolder: Bool { field?.name == "folder" && kind.isFolder && !adding.via.isEmpty }

    private var empty: Bool {
        switch step {
        case .key: adding.key.trimmingCharacters(in: .whitespaces).isEmpty
        case .field(let name): adding.typed[name]?.isBlank != false
        case .machine, .finish: false
        }
    }

    private var blocked: Bool { empty && (step == .key || field?.required == true) }

    private var action: String {
        if step != .finish { return empty ? (blocked ? "Continue" : "Skip") : "Continue" }
        if adding.made != nil { return "Try again" }
        return adding.connects ? "Add and connect" : "Add it"
    }

    var body: some View {
        Form {
            if at == 0 {
                Section {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: ResourceRow.symbol(forType: kind.type))
                            .font(.title)
                            .foregroundStyle(.secondary)
                            .frame(width: 40)
                        Text(kind.blurb).foregroundStyle(.secondary)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            }

            if let trouble = adding.trouble, step == .finish {
                Section {
                    Label("It is added, but it did not answer", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(trouble)
                } footer: {
                    Text("Go back to check your answers, then try again.")
                }
            }

            question

            if let failure = adding.failure {
                Section { Text(failure).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(kind.label)
        .inlineTitle()
        .safeAreaInset(edge: .top, spacing: 0) {
            if steps.count > 1 { progress }
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: next) {
                Group {
                    if adding.working { ProgressView() } else { Text(action) }
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .disabled(blocked || adding.working)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
        .navigationDestination(isPresented: $onward) {
            AddStep(adding: adding, at: at + 1)
        }
        .task {
            if picksFolder {
                looking = true
                folders = (try? await adding.connection.run(Operations.discovered, .init(via: adding.via)).folders) ?? []
                looking = false
            }
            if step != .finish && folders.isEmpty { typing = true }
        }
    }

    private var progress: some View {
        HStack(spacing: 6) {
            ForEach(steps.indices, id: \.self) { index in
                Capsule()
                    .fill(index <= at ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                    .frame(height: 4)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(at + 1) of \(steps.count)")
    }

    @ViewBuilder
    private var question: some View {
        switch step {
        case .key:
            Section {
                TextField(kind.names, text: $adding.key).plainTyping().focused($typing).onSubmit(next)
            } header: {
                heading(kind.names)
            }
        case .machine:
            choices("Which machine is the folder on?", adding.machines.map { ($0.key, Self.name(of: $0), nil) }, chosen: adding.via) {
                if adding.via != $0 { adding.typed["folder"] = .text("") }
                adding.via = $0
            }
        case .field:
            if let field {
                if looking {
                    Section { ProgressView().frame(maxWidth: .infinity) }
                } else if picksFolder && !folders.isEmpty {
                    choices("Which folder?", folders.map { ($0, $0.split(separator: "/").last.map(String.init) ?? $0, $0) }, chosen: adding.typed[field.name]?.text) {
                        adding.typed[field.name] = .text($0)
                    }
                } else if field.kind == "choice" {
                    choices(field.label, (field.options ?? []).map { ($0.value, $0.label, nil) },
                            chosen: adding.typed[field.name]?.text, help: field.help) {
                        adding.typed[field.name] = .text($0)
                    }
                } else {
                    Section {
                        SettingInput(field: field, saved: false, value: $adding.typed[field.name])
                            .focused($typing)
                            .onSubmit { if !field.manyLines { next() } }
                    } header: {
                        if field.kind != "boolean" { heading(field.label) }
                    } footer: {
                        if let help = field.help { Text(help).font(.subheadline) }
                    }
                }
            }
        case .finish:
            finish
        }
    }

    @ViewBuilder
    private var finish: some View {
        if adding.made == nil {
            if adding.administrator {
                choices("Who can use it?", [
                    ("everyone", "Everyone here", "Anyone signed in here can use it, and so can agents."),
                    ("me", "Only me", "Nobody else sees it or what it adds."),
                ], chosen: adding.everyone ? "everyone" : "me") { adding.everyone = $0 == "everyone" }
            } else {
                Section { Text("Only you will see it. An administrator adds what everyone shares.").foregroundStyle(.secondary) }
            }
        }

        Section {
            DisclosureGroup("Advanced") {
                advanced("Name", help: "What lists call it. Leave it empty and xixo names it.") {
                    TextField("Name", text: $adding.name)
                }
                if adding.made == nil && !kind.asksForKey {
                    advanced("Key", help: "What tools and addresses call it. Leave it empty and xixo picks one. It cannot be changed later.") {
                        TextField("Key", text: $adding.key).plainTyping()
                    }
                }
                if kind.routable && !kind.isFolder && !adding.machines.isEmpty {
                    Picker("Reached through", selection: $adding.via) {
                        Text("Directly").tag("")
                        ForEach(adding.machines) { Text(Self.name(of: $0)).tag($0.key) }
                    }
                }
                ForEach(kind.asked(adding.typed).filter { !$0.asks }) { field in
                    if field.kind == "boolean" || field.kind == "choice" {
                        VStack(alignment: .leading, spacing: 4) {
                            SettingInput(field: field, saved: false, value: $adding.typed[field.name])
                            if let help = field.help { Text(help).font(.footnote).foregroundStyle(.secondary) }
                        }
                    } else {
                        advanced(field.label, help: field.help) {
                            SettingInput(field: field, saved: false, value: $adding.typed[field.name])
                        }
                    }
                }
            }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.title3.weight(.semibold))
            .foregroundStyle(Color.primary)
            .textCase(nil)
            .padding(.bottom, 4)
    }

    private func advanced(_ label: String, help: String?, @ViewBuilder input: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.subheadline.weight(.medium))
            input()
            if let help { Text(help).font(.footnote).foregroundStyle(.secondary) }
        }
        .padding(.vertical, 2)
    }

    private func choices(_ title: String, _ options: [(value: String, label: String, says: String?)], chosen: String?, help: String? = nil,
                         pick: @escaping (String) -> Void) -> some View {
        Section {
            ForEach(options, id: \.value) { option in
                Button {
                    pick(option.value)
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.label).foregroundStyle(Color.primary)
                            if let says = option.says { Text(says).font(.footnote).foregroundStyle(.secondary) }
                        }
                        Spacer(minLength: 0)
                        if option.value == chosen {
                            Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(.tint)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option.value == chosen ? .isSelected : [])
            }
        } header: {
            heading(title)
        } footer: {
            if let help { Text(help).font(.subheadline) }
        }
    }

    private static func name(of machine: Resource) -> String {
        machine.key == ResourceGroup.local ? "xixo server" : machine.shown
    }

    private func next() {
        guard !blocked, !adding.working else { return }
        if step == .finish {
            Task { await adding.add(store: store, open: openURL) }
        } else {
            onward = true
        }
    }
}

struct SettingInput: View {
    let field: ResourceKind.Field
    let saved: Bool
    @Binding var value: SettingValue?

    private var text: Binding<String> {
        Binding(get: { value?.text ?? "" }, set: { value = .text($0) })
    }

    var body: some View {
        let prompt = saved ? "Saved" : (field.placeholder ?? field.label)

        if field.kind == "boolean" {
            Toggle(field.label, isOn: Binding(get: { value == .flag(true) }, set: { value = .flag($0) }))
        } else if field.kind == "choice" {
            Picker(field.label, selection: text) {
                if value?.isBlank != false && field.options?.contains(where: { $0.value.isEmpty }) != true { Text("Choose").tag("") }
                ForEach(field.options ?? [], id: \.value) { Text($0.label).tag($0.value) }
            }
        } else if field.secret {
            SecureField(prompt, text: text).plainTyping()
        } else if field.manyLines {
            TextField(prompt, text: text, axis: .vertical).lineLimit(2...8).plainTyping()
        } else {
            TextField(prompt, text: text).plainTyping(url: field.name.contains("url") || field.name == "endpoint")
        }
    }
}
