import SwiftUI
import Masks
import XixoKit

struct PhoneSettings: View {
    let connection: Connection

    @Environment(Store.self) private var store
    @State private var places: [Place] = []
    @State private var organizers: [Organizer] = []
    @State private var loaded = false
    @State private var editing = false
    @State private var prompt = ""
    @State private var saving = false
    @State private var failure: String?
    @State private var destination: Destination?

    private var folders: [Place] {
        places.filter { $0.organizable || $0.defaultStorage }
    }

    private var target: Place? {
        if let destination, let chosen = places.first(where: { $0.id == destination.id }) { return chosen }
        return places.first { $0.defaultStorage }
    }

    private var organizer: Organizer? {
        guard let target else { return nil }
        return organizers.first { $0.folder.id == target.id }
    }

    var body: some View {
        Section {
            #if os(iOS)
            photosToggle
            if PhoneSync.shared.photos {
                ForEach(PhoneSync.Category.allCases) { category in
                    Toggle(category.shown, isOn: Binding(
                        get: { PhoneSync.shared.categories.contains(category) },
                        set: { PhoneSync.shared.sync(category, on: $0) }
                    ))
                    .padding(.leading, 20)
                }
            }
            Toggle("Use cellular data", isOn: Binding(get: { PhoneSync.shared.cellular }, set: { PhoneSync.shared.useCellular($0) }))
            #endif

            if !loaded {
                ProgressView()
            } else if folders.isEmpty {
                Text("Nothing accepts uploads yet. Attach storage on Resources.")
                    .foregroundStyle(.secondary)
            } else {
                Picker("Lands in", selection: Binding(get: { target?.id ?? "" }, set: { choose($0) })) {
                    ForEach(folders) { place in
                        Text(place.defaultStorage ? "\(place.shown) (default)" : place.shown).tag(place.id)
                    }
                }
            }

            #if os(iOS)
            status
            #endif
        } header: {
            Text("Phone sync")
        } footer: {
            Text("What you pick from this phone goes to \(Phone.root)/ in this folder, in the background. Recordings made in xixo upload as soon as you save them. Recordings from the Voice Memos app arrive through the share sheet, or through a Mac that keeps them. Uploads use Wi-Fi only, unless Use cellular data is on. Nothing is uploaded twice. An iPhone lets no app read your messages or calls. A Mac you link can keep them: turn on Keep my Messages or Keep my call history when you link it up.")
        }
        .task { await load() }
        .sheet(isPresented: $editing) { promptSheet }

        if loaded, let target {
            Section {
                if let organizer {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(organizer.prompt).font(.callout)
                        Text(organizerState(organizer)).font(.footnote).foregroundStyle(.secondary)
                    }
                    Button("Change how it is filed") { prompt = organizer.prompt; editing = true }
                } else if target.organizable {
                    Button("File what the phone adds…") { prompt = Self.suggested; editing = true }
                } else {
                    Text("Filing works on a folder that a machine running xixo link shares writable. Pick one above to file what the phone adds.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let failure {
                    Text(failure).font(.footnote).foregroundStyle(.red)
                }
            } header: {
                Text("Filing")
            } footer: {
                Text("Optional. An organizer moves what lands in \(target.shown) into folders by a prompt, every hour, and asks before any move it is unsure about.")
            }
        }
    }

    #if os(iOS)
    private var photosToggle: some View {
        let sync = PhoneSync.shared

        return Toggle("Sync phone", isOn: Binding(
            get: { sync.photos },
            set: { on in
                Task {
                    if on {
                        if await sync.turnOnPhotos() { await store.syncPhone() }
                    } else {
                        sync.turnOffPhotos()
                    }
                }
            }
        ))
    }

    @ViewBuilder
    private var status: some View {
        let sync = PhoneSync.shared

        if sync.photos || sync.memos > 0 {
            LabeledContent("Synced", value: sync.ledger.done.count.formatted())
            LabeledContent("Left", value: (sync.waiting + sync.memos + sync.inFlight).formatted())
            LabeledContent("Now", value: syncState(sync))
            Text(sync.ledger.lastTold ?? lastChecked(sync))
                .font(.footnote)
                .foregroundStyle(sync.ledger.lastTold == nil ? Color.secondary : Color.red)
            Button("Sync now") { Task { await store.syncPhone(retrying: true) } }
                .disabled(sync.running)
        } else if sync.authorized == .denied {
            Text("Allow xixo to read your photos in Settings to sync them.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func syncState(_ sync: PhoneSync) -> String {
        if let waiting = sync.waitingFor { return waiting }
        if sync.inFlight > 0 { return sync.inFlight == 1 ? "Uploading 1 item" : "Uploading \(sync.inFlight) items" }
        if sync.running { return "Looking for new items" }
        if sync.waiting + sync.memos > 0 { return "Between batches" }
        return "Up to date"
    }

    private func lastChecked(_ sync: PhoneSync) -> String {
        guard let last = sync.ledger.lastRunAt else { return "Not checked yet." }
        return "Last checked \(last.formatted(.relative(presentation: .named)))."
    }
    #endif

    private func choose(_ id: String) {
        guard let place = places.first(where: { $0.id == id }) else { return }
        destination = place.defaultStorage ? nil : Destination(origin: connection.origin, id: place.id, name: place.shown)
        Destination.set(destination, for: connection.origin)
    }

    private var promptSheet: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("How should phone content be filed?", text: $prompt, axis: .vertical)
                        .lineLimit(6...16)
                } footer: {
                    Text("Name the folders in your own words. The organizer proposes moves it is unsure about and makes the sure ones on its own.")
                }
            }
            .navigationTitle(organizer == nil ? "File phone content" : "Change the organizer")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { editing = false } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView()
                    } else {
                        Button("Save") { Task { await save() } }
                            .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }

    static let suggested = """
    Files under \(Phone.root)/ come from my phone. File photos and videos from \(Phone.root)/\(Phone.Folder.photos.rawValue)/ \
    under Photos by year and month. File voice memos from \(Phone.root)/\(Phone.Folder.memos.rawValue)/ under Voice Memos \
    by year. Put receipts and statements under Documents/Finance, other documents under Documents by what they are about, \
    and leave anything you are unsure about where it is.
    """

    private func organizerState(_ organizer: Organizer) -> String {
        if organizer.running { return "Running now." }
        if organizer.paused { return "Paused." }
        if let failure = organizer.failure { return "Last run failed: \(failure)" }
        var parts: [String] = []
        if organizer.waiting > 0 { parts.append("\(organizer.waiting) moves wait for you") }
        if let next = organizer.nextRunAt { parts.append("next run \(next.formatted(.relative(presentation: .named)))") }
        return parts.isEmpty ? "Runs by hand." : parts.joined(separator: ", ") + "."
    }

    private func load() async {
        destination = Destination.current(for: connection.origin)

        do {
            async let places = connection.run(Operations.places, Empty()).resources
            async let organizers = connection.run(Operations.organizers, Empty()).organizers
            self.places = try await places
            self.organizers = try await organizers
            if let destination, !self.places.contains(where: { $0.id == destination.id }) {
                self.destination = nil
                Destination.set(nil, for: connection.origin)
            }
            loaded = true
        } catch is CancellationError {
        } catch {
            failure = store.failed(error)
            loaded = true
        }
    }

    private func save() async {
        guard let target else { return }
        saving = true
        defer { saving = false }

        do {
            let saved = try await connection.run(Operations.saveOrganizer, .init(id: organizer?.id, folderId: organizer == nil ? target.id : nil,
                                                                                prompt: prompt.trimmingCharacters(in: .whitespacesAndNewlines)))
            organizers.removeAll { $0.id == saved.saveOrganizer.organizer.id }
            organizers.append(saved.saveOrganizer.organizer)
            failure = nil
            editing = false
        } catch {
            failure = store.failed(error)
        }
    }
}
