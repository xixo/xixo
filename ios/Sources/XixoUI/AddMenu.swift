import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import Masks
import XixoKit

struct AddMenu: View {
    let connection: Connection
    let see: (AddPlace) -> Void
    let landed: (String?) async -> Void

    @Environment(Store.self) private var store
    @State private var picked: [PhotosPickerItem] = []
    @State private var pickingPhotos = false
    @State private var pickingFiles = false
    @State private var writing = false
    @State private var linking = false
    @State private var scanning = false
    @State private var attaching = false
    @State private var text = ""
    @State private var title = ""
    @State private var link = ""
    @State private var progress: Progress?
    @State private var told: String?
    @State private var kept = 0
    @State private var shooting = false
    @State private var recording = false
    @State private var adding = false
    @State private var chosen: AddChoice?
    @State private var seeing: AddPlace?

    struct Progress: Equatable {
        var done: Int
        var total: Int
    }

    var body: some View {
        Button { adding = true } label: {
            if let progress {
                ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                    .progressViewStyle(.circular)
            } else {
                Label("Add", systemImage: "plus")
            }
        }
        .disabled(progress != nil)
        .sensoryFeedback(.selection, trigger: adding) { _, opened in opened }
        .sheet(isPresented: $adding, onDismiss: open) {
            AddPanel { choice in
                if choice == .files {
                    pickingFiles = true
                } else {
                    chosen = choice
                    adding = false
                }
            } see: { place in
                seeing = place
                adding = false
            }
            .presentationDetents([.height(AddPanel.height)])
            .presentationDragIndicator(.visible)
            .fileImporter(isPresented: $pickingFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
                guard case .success(let urls) = result, !urls.isEmpty else { return }
                adding = false
                Task { await send(files: urls) }
            }
        }
        .onChange(of: store.pending, initial: true) { _, route in
            switch route {
            case .photos: if store.take(.photos) { pickingPhotos = true }
            case .note: if store.take(.note) { writing = true }
            case .link: if store.take(.link) { linking = true }
            #if os(iOS)
            case .scan: if store.take(.scan), Scanner.isSupported { scanning = true }
            case .memo: if store.take(.memo) { recording = true }
            #endif
            default: break
            }
        }
        .photosPicker(isPresented: $pickingPhotos, selection: $picked, maxSelectionCount: 20, matching: .any(of: [.images, .videos]))
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task { await send(photos: items) }
        }
        .sheet(isPresented: $writing) { noteSheet }
        #if os(iOS)
        .fullScreenCover(isPresented: $scanning) {
            Scanner { pages in
                scanning = false
                if !pages.isEmpty { Task { await send(scan: pages) } }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $recording) {
            VoiceMemo { recording = false }
                .presentationDetents([.medium])
                .interactiveDismissDisabled()
        }
        .fullScreenCover(isPresented: $shooting) {
            Camera { image in
                shooting = false
                if let image { Task { await send(photo: image) } }
            }
            .ignoresSafeArea()
        }
        #endif
        .sensoryFeedback(.success, trigger: kept)
        .sheet(isPresented: $linking) { linkSheet }
        .sheet(isPresented: $attaching) { AddResource(connection: connection) }
        .alert("Added", isPresented: Binding(get: { told != nil }, set: { if !$0 { told = nil } })) {
            Button("OK") {}
        } message: {
            Text(told ?? "")
        }
    }

    private func open() {
        if let place = seeing {
            seeing = nil
            see(place)
        }

        guard let choice = chosen else { return }
        chosen = nil

        switch choice {
        case .ask: store.section = .ask
        case .todo: store.pending = .todos
        case .camera: shooting = true
        case .memo: recording = true
        case .photos: pickingPhotos = true
        case .scan: scanning = true
        case .files: break
        case .note: writing = true
        case .link: linking = true
        case .resource: attaching = true
        }
    }

    private var noteSheet: some View {
        NoteEditor(title: $title, text: $text) {
            writing = false
        } keep: {
            writing = false
            Task { await send(Outgoing(text: text, title: title)) }
        }
    }

    private var linkSheet: some View {
        NavigationStack {
            Form {
                TextField("https://", text: $link)
                    .plainTyping(url: true)
                Text("A page is snapshotted when a machine can render it. A file is downloaded into storage.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .navigationTitle("Keep a link")
            .inlineTitle()
            .onAppear { if link.isEmpty, let pasted = Clipboard.url { link = pasted.absoluteString } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { linking = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Keep") {
                        linking = false
                        Task { await send(Outgoing(url: URL(string: link.trimmingCharacters(in: .whitespaces)))) }
                    }
                    .disabled(URL(string: link.trimmingCharacters(in: .whitespaces))?.scheme == nil)
                }
            }
        }
    }

    private func send(photos items: [PhotosPickerItem]) async {
        progress = Progress(done: 0, total: items.count)
        defer { progress = nil }
        var last: String?
        var kept = 0, twins = 0, failed = 0

        for item in items {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { failed += 1; continue }
                let type = item.supportedContentTypes.first ?? .data
                let name = Phone.filename(for: item, type: type)
                let upload = try await connection.upload(data, named: name, type: type.preferredMIMEType ?? "application/octet-stream",
                                                         at: Phone.path(.photos, name), into: destination)
                upload.duplicate ? (twins += 1) : (kept += 1)
                last = upload.id
            } catch {
                failed += 1
                if store.failed(error) == nil { return }
            }
            progress?.done += 1
        }

        await finish(kept: kept, twins: twins, failed: failed, last: items.count == 1 ? last : nil)
    }

    private func send(files urls: [URL]) async {
        progress = Progress(done: 0, total: urls.count)
        defer { progress = nil }
        var last: String?
        var kept = 0, twins = 0, failed = 0

        for url in urls {
            let granted = url.startAccessingSecurityScopedResource()
            defer { if granted { url.stopAccessingSecurityScopedResource() } }

            do {
                let data = try Data(contentsOf: url)
                let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
                let upload = try await connection.upload(data, named: url.lastPathComponent, type: type, at: Phone.path(.files, url.lastPathComponent), into: destination)
                upload.duplicate ? (twins += 1) : (kept += 1)
                last = upload.id
            } catch {
                failed += 1
                if store.failed(error) == nil { return }
            }
            progress?.done += 1
        }

        await finish(kept: kept, twins: twins, failed: failed, last: urls.count == 1 ? last : nil)
    }

    #if os(iOS)
    private func send(photo image: UIImage) async {
        progress = Progress(done: 0, total: 1)
        defer { progress = nil }

        guard let data = image.jpegData(compressionQuality: 0.9) else { return }
        let name = TakenPhoto.filename()

        do {
            let upload = try await connection.upload(data, named: name, type: "image/jpeg", at: Phone.path(.photos, name), into: destination)
            kept += 1
            await landed(upload.id)
        } catch {
            told = store.failed(error)
        }
    }

    private func send(scan pages: [UIImage]) async {
        progress = Progress(done: 0, total: 1)
        defer { progress = nil }

        guard let data = ScannedPDF.data(pages) else {
            told = "The scan held no pages."
            return
        }

        let name = ScannedPDF.filename()

        do {
            let upload = try await connection.upload(data, named: name, type: "application/pdf", at: Phone.path(.scans, name), into: destination)
            kept += 1
            await landed(upload.id)
        } catch {
            told = store.failed(error)
        }
    }
    #endif

    private func send(_ outgoing: Outgoing) async {
        progress = Progress(done: 0, total: 1)
        defer { progress = nil }
        text = ""
        title = ""
        link = ""

        do {
            let shared = try await connection.share(outgoing)
            if shared.failed { told = shared.told } else { kept += 1 }
            await landed(shared.id)
            if shared.id == nil && !shared.failed { told = shared.told }
        } catch {
            told = store.failed(error)
        }
    }

    private var destination: String? {
        Destination.current(for: connection.origin)?.id
    }

    private func finish(kept count: Int, twins: Int, failed: Int, last: String?) async {
        if count + twins > 0 { kept += 1 }
        if let last {
            await landed(last)
        } else {
            told = [(count, "kept"), (twins, "already there"), (failed, "failed")].filter { $0.0 > 0 }
                .map { "\($0.0) \($0.1)" }.joined(separator: ", ") + "."
            await landed(nil)
        }
    }
}

enum Phone {
    enum Folder: String {
        case photos = "Camera"
        case files = "Files"
        case scans = "Scans"
        case shared = "Shared"
        case memos = "Voice Memos"
        case pages = "Pages"
    }

    static let root = "iPhone"

    static func path(_ folder: Folder, _ filename: String, at date: Date = .now) -> String {
        let month = date.formatted(.iso8601.year().month())
        return "\(root)/\(folder.rawValue)/\(month)/\(filename)"
    }

    static func filename(for item: PhotosPickerItem, type: UTType) -> String {
        let stem = item.itemIdentifier?.split(separator: "/").first.map(String.init) ?? UUID().uuidString
        let ext = type.preferredFilenameExtension ?? "bin"
        return "\(stem).\(ext)"
    }
}
