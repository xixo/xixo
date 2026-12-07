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

    private var store_: Place? {
        places.first { $0.defaultStorage } ?? places.first
    }

    private var organizer: Organizer? {
        guard let folder = store_ else { return nil }
        return organizers.first { $0.folder.id == folder.id }
    }

    var body: some View {
        #if os(iOS)
        photosSection
        #endif

        Section {
            if !loaded {
                ProgressView()
            } else if let folder = store_ {
                LabeledContent("Lands in", value: folder.shown)
                LabeledContent("Under", value: "\(Phone.root)/")

                if let organizer {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(organizer.prompt).font(.callout)
                        Text(organizerState(organizer)).font(.footnote).foregroundStyle(.secondary)
                    }
                    Button("Change how it is organized") { prompt = organizer.prompt; editing = true }
                } else if folder.organizable {
                    Button("Organize phone content…") { prompt = Self.suggested; editing = true }
                } else {
                    Text("Organizers work on a folder a machine running xixo link shares writable. Attach one as the default storage to organize what the phone adds.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("Nothing accepts uploads yet. Attach storage on Resources.")
                    .foregroundStyle(.secondary)
            }

            if let failure {
                Text(failure).font(.footnote).foregroundStyle(.red)
            }
        } header: {
            Text("From this phone")
        } footer: {
            Text("Photos, files, and shares from this phone land under \(Phone.root)/ in the default storage. An organizer files them by a prompt, every hour, and asks before it moves anything it is unsure about.")
        }
        .task { await load() }
        .sheet(isPresented: $editing) { promptSheet }
    }

    #if os(iOS)
    @ViewBuilder
    private var photosSection: some View {
        let backup = PhotoBackup.shared

        Section {
            Toggle("Back up new photos", isOn: Binding(
                get: { backup.enabled },
                set: { on in
                    Task {
                        if on {
                            if await backup.turnOn() { await backup.sync(connection: connection) }
                        } else {
                            backup.turnOff()
                        }
                    }
                }
            ))

            if backup.enabled {
                if backup.inFlight > 0 {
                    LabeledContent("Uploading", value: "\(backup.inFlight)")
                } else if backup.pending > 0 {
                    LabeledContent("Waiting", value: "\(backup.pending)")
                }
                LabeledContent("Backed up", value: "\(backup.ledger.done.count)")
                if let last = backup.ledger.lastRunAt {
                    LabeledContent("Last checked", value: last.formatted(.relative(presentation: .named)))
                }
                if let told = backup.ledger.lastTold {
                    Text(told).font(.footnote).foregroundStyle(.red)
                }
                Button("Check now") { Task { await backup.sync(connection: connection) } }
            } else if backup.authorized == .denied {
                Text("Allow xixo to read your photos in Settings to back them up.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Photos")
        } footer: {
            Text("Photos and videos taken after you turn this on are uploaded over Wi-Fi to \(Phone.root)/\(Phone.Folder.photos.rawValue)/, in the background. A photo xixo already holds is not uploaded twice.")
        }
    }
    #endif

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
            .navigationTitle(organizer == nil ? "Organize phone content" : "Change the organizer")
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
    under Photos by year and month. Put receipts and statements under Documents/Finance, other documents under Documents \
    by what they are about, and leave anything you are unsure about where it is.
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
        do {
            async let places = connection.run(Operations.places, Empty()).resources
            async let organizers = connection.run(Operations.organizers, Empty()).organizers
            self.places = try await places
            self.organizers = try await organizers
            loaded = true
        } catch is CancellationError {
        } catch {
            failure = store.failed(error)
            loaded = true
        }
    }

    private func save() async {
        guard let folder = store_ else { return }
        saving = true
        defer { saving = false }

        do {
            let saved = try await connection.run(Operations.saveOrganizer, .init(id: organizer?.id, folderId: organizer == nil ? folder.id : nil,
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
