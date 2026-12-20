import SwiftUI

enum AddChoice: CaseIterable, Identifiable {
    case ask, todo, camera, memo, photos, scan, files, note, link, resource

    var id: Self { self }

    var title: String {
        switch self {
        case .ask: "Ask xixo"
        case .todo: "Add a todo"
        case .camera: "Take a photo"
        case .memo: "Record a voice memo"
        case .photos: "Choose photos"
        case .scan: "Scan a document"
        case .files: "Choose files"
        case .note: "Add a note"
        case .link: "Keep a link"
        case .resource: "Add a resource"
        }
    }

    var symbol: String {
        switch self {
        case .ask: "sparkles"
        case .todo: Look.todo.symbol
        case .camera: "camera"
        case .memo: "mic"
        case .photos: "photo.on.rectangle"
        case .scan: "doc.viewfinder"
        case .files: "folder"
        case .note: "note.text"
        case .link: "link"
        case .resource: "externaldrive.badge.plus"
        }
    }

    var place: AddPlace? {
        switch self {
        case .ask: .asks
        case .todo: .todos
        case .camera: nil
        case .photos: .photos
        case .memo: .recordings
        case .scan: .documents
        case .files: .files
        case .note: .notes
        case .link: .links
        case .resource: .resources
        }
    }

    @MainActor static var offered: [AddChoice] {
        allCases.filter { choice in
            #if os(iOS)
            switch choice {
            case .camera: return Camera.isAvailable
            case .scan: return Scanner.isSupported
            default: return true
            }
            #else
            return choice != .camera && choice != .memo && choice != .scan
            #endif
        }
    }
}

enum AddPlace {
    case asks, todos, photos, recordings, documents, files, notes, links, resources

    var name: String {
        switch self {
        case .asks: "Asks"
        case .todos: "To do"
        case .photos: "Photos"
        case .recordings: "Recordings"
        case .documents: "Documents"
        case .files: "Files"
        case .notes: "Notes"
        case .links: "Links"
        case .resources: "Resources"
        }
    }
}

struct AddPanel: View {
    var offered = AddChoice.offered
    let choose: (AddChoice) -> Void
    let see: (AddPlace) -> Void

    @Environment(\.dismiss) private var dismiss
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var vertical
    private var covers: Bool { vertical == .compact }
    #else
    private let covers = true
    #endif

    private static let tallest: CGFloat = 52
    private static let above: CGFloat = 24
    private static let below: CGFloat = 8

    static var height: CGFloat { CGFloat(AddChoice.offered.count) * tallest + above + below }

    var body: some View {
        GeometryReader { space in
            let columns = space.size.height < 400 ? 2 : 1
            let deep = (offered.count + columns - 1) / columns
            let tall = min(Self.tallest, max(0, space.size.height - Self.above - Self.below) / CGFloat(deep))

            HStack(alignment: .top, spacing: 24) {
                ForEach(0..<columns, id: \.self) { column in
                    VStack(spacing: 0) {
                        ForEach(offered.dropFirst(column * deep).prefix(deep)) { choice in
                            AddRow(choice: choice, tall: tall) { choose(choice) } see: { see($0) }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, Self.above)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .overlay(alignment: .bottomTrailing) {
            if covers {
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .padding(20)
            }
        }
        #if os(macOS)
        .frame(width: 380, height: Self.height + 52)
        #endif
    }
}

private struct AddRow: View {
    let choice: AddChoice
    let tall: CGFloat
    let action: () -> Void
    let see: (AddPlace) -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: 16) {
                    Image(systemName: choice.symbol)
                        .font(.system(size: 19, weight: .medium))
                        .frame(width: 28)
                    Text(choice.title)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Spacer(minLength: 8)
                }
                .frame(height: tall)
                .contentShape(Rectangle())
            }
            .buttonStyle(RowPress())

            if let place = choice.place {
                Button { see(place) } label: {
                    HStack(spacing: 4) {
                        Text(place.name).lineLimit(1).minimumScaleFactor(0.5)
                        Image(systemName: "chevron.right").imageScale(.small)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(height: tall)
                    .padding(.leading, 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(RowPress())
                .accessibilityLabel("Open \(place.name)")
            }
        }
    }
}

private struct RowPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.4 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
