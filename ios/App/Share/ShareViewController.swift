import SwiftUI
import UIKit
import UniformTypeIdentifiers
import Masks
import XixoKit

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()

        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        let sheet = UIHostingController(rootView: ShareSheet(items: items) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        })

        addChild(sheet)
        view.addSubview(sheet.view)
        sheet.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            sheet.view.topAnchor.constraint(equalTo: view.topAnchor),
            sheet.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            sheet.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            sheet.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        sheet.didMove(toParent: self)
    }
}

struct ShareSheet: View {
    let items: [NSExtensionItem]
    let finish: () -> Void

    @State private var outgoing = Outgoing()
    @State private var gathered = false
    @State private var connection: Connection?
    @State private var sending = false
    @State private var result: Shared?
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            List {
                if connection == nil {
                    ContentUnavailableView("Not signed in", systemImage: "person.crop.circle.badge.exclamationmark",
                                           description: Text("Open xixo and sign in, then share again."))
                } else if !gathered {
                    HStack { Spacer(); ProgressView(); Spacer() }
                } else {
                    Section {
                        ForEach(Array(outgoing.files.enumerated()), id: \.offset) { _, file in
                            Label {
                                VStack(alignment: .leading) {
                                    Text(file.filename ?? "File").lineLimit(1)
                                    Text(ByteCountFormatter.string(fromByteCount: Int64(file.data.count), countStyle: .file))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: "doc")
                            }
                        }
                        if let url = outgoing.url {
                            Label(url.absoluteString, systemImage: "link").lineLimit(2)
                        }
                        if let text = outgoing.text, !text.isEmpty {
                            Label(text, systemImage: "note.text").lineLimit(4)
                        }
                        if outgoing.isEmpty {
                            Text("Nothing here can be shared to xixo.").foregroundStyle(.secondary)
                        }
                    } header: {
                        Text("Sharing to \(connection.map { Address.display($0.origin) } ?? "xixo")")
                    }

                    if let result {
                        Section {
                            Label(result.told, systemImage: result.failed ? "exclamationmark.triangle" : "checkmark.circle")
                                .foregroundStyle(result.failed ? .red : .green)
                        }
                    } else if let failure {
                        Section { Text(failure).foregroundStyle(.red) }
                    }
                }
            }
            .navigationTitle("xixo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(result == nil ? "Cancel" : "Done") { finish() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if sending {
                        ProgressView()
                    } else if result == nil {
                        Button("Share") { Task { await send() } }
                            .disabled(connection == nil || !gathered || outgoing.isEmpty)
                    }
                }
            }
        }
        .task {
            connection = Connection.restore()
            outgoing = await Gatherer.gather(items)
            gathered = true
            if let connection { await Reports.shared.send(through: connection) }
        }
    }

    private func send() async {
        guard let connection else { return }
        sending = true
        defer { sending = false }

        do {
            let shared = try await connection.share(outgoing)
            result = shared
            if !shared.failed {
                try? await Task.sleep(for: .seconds(1))
                finish()
            }
        } catch {
            Reports.shared.caught(error, doing: "Sharing", screen: "/share")
            failure = error.localizedDescription
            await Reports.shared.send(through: connection)
        }
    }
}

@MainActor
enum Gatherer {
    nonisolated static let limit = 200 * 1024 * 1024

    static func gather(_ items: [NSExtensionItem]) async -> Outgoing {
        var outgoing = Outgoing()

        for item in items {
            if let title = item.attributedContentText?.string, outgoing.title == nil, item.attachments?.isEmpty == false {
                outgoing.title = String(title.prefix(80))
            }

            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                    if let url = try? await load(URL.self, from: provider, as: .fileURL), let part = file(at: url) {
                        outgoing.files.append(part)
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier)
                            || provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier) {
                    if let part = await representation(from: provider) { outgoing.files.append(part) }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    if let url = try? await load(URL.self, from: provider, as: .url), url.scheme?.hasPrefix("http") == true {
                        outgoing.url = url
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    if let text = try? await load(String.self, from: provider, as: .plainText) {
                        outgoing.text = [outgoing.text, text].compactMap { $0 }.joined(separator: "\n\n")
                    }
                }
            }
        }

        if outgoing.url == nil, let text = outgoing.text, let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
           url.scheme?.hasPrefix("http") == true, !text.contains(" ") {
            outgoing.url = url
            outgoing.text = nil
        }

        if outgoing.files.isEmpty && outgoing.url == nil && outgoing.text == nil { outgoing.title = nil }

        return outgoing
    }

    private static func load<T: Sendable>(_ type: T.Type, from provider: NSItemProvider, as uttype: UTType) async throws -> T? {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<T?, Error>) in
            provider.loadItem(forTypeIdentifier: uttype.identifier) { value, error in
                if let error { done.resume(throwing: error); return }
                if let value = value as? T { done.resume(returning: value); return }
                if T.self == String.self, let data = value as? Data { done.resume(returning: String(decoding: data, as: UTF8.self) as? T); return }
                if T.self == URL.self, let data = value as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    done.resume(returning: url as? T)
                    return
                }
                done.resume(returning: nil)
            }
        }
    }

    private static func representation(from provider: NSItemProvider) async -> Part? {
        let identifier = provider.registeredTypeIdentifiers.first ?? UTType.data.identifier
        let suggested = provider.suggestedName

        return await withCheckedContinuation { done in
            provider.loadFileRepresentation(forTypeIdentifier: identifier) { url, _ in
                done.resume(returning: url.flatMap { file(at: $0, suggested: suggested) })
            }
        }
    }

    nonisolated private static func file(at url: URL, suggested: String? = nil) -> Part? {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url), data.count <= limit else { return nil }
        let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        var name = url.lastPathComponent
        if let suggested, !suggested.isEmpty {
            name = suggested.contains(".") ? suggested : "\(suggested).\(url.pathExtension)"
        }

        return Outgoing.file(data, named: name, type: type)
    }
}
