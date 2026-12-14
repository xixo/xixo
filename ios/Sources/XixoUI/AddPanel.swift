import SwiftUI

enum AddChoice: CaseIterable, Identifiable {
    case camera, memo, photos, scan, files, note, link

    var id: Self { self }

    var title: String {
        switch self {
        case .camera: "Take a photo"
        case .memo: "Record a voice memo"
        case .photos: "Choose photos"
        case .scan: "Scan a document"
        case .files: "Choose files"
        case .note: "Add a note"
        case .link: "Keep a link"
        }
    }

    var symbol: String {
        switch self {
        case .camera: "camera.fill"
        case .memo: "mic.fill"
        case .photos: "photo.on.rectangle"
        case .scan: "doc.viewfinder"
        case .files: "folder.fill"
        case .note: "note.text"
        case .link: "link"
        }
    }

    var tint: Color {
        switch self {
        case .camera, .photos: .teal
        case .memo: .orange
        case .scan: .red
        case .files: .indigo
        case .note: .yellow
        case .link: .blue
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

struct AddPanel: View {
    let choose: (AddChoice?) -> Void

    private var rows: [[AddChoice]] {
        stride(from: 0, to: AddChoice.offered.count, by: 2).map { Array(AddChoice.offered[$0..<min($0 + 2, AddChoice.offered.count)]) }
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { choose(nil) }
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Add to xixo")
                        .font(.largeTitle.bold())
                    Spacer()
                    Button { choose(nil) } label: {
                        Image(systemName: "xmark")
                            .font(.title3.weight(.semibold))
                            .frame(width: 44, height: 44)
                            .background(.thickMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }

                VStack(spacing: 12) {
                    ForEach(rows, id: \.self) { row in
                        HStack(spacing: 12) {
                            ForEach(row) { choice in
                                AddTile(choice: choice) { choose(choice) }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
        }
    }
}

struct AddTile: View {
    let choice: AddChoice
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: choice.symbol)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(choice.tint.gradient, in: Circle())
                Spacer(minLength: 12)
                Text(choice.title)
                    .font(.headline)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
            .padding(18)
            .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .buttonStyle(TilePress())
    }
}

private struct TilePress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

extension View {
    func coverOrSheet<Content: View>(isPresented: Binding<Bool>, onDismiss: @escaping () -> Void,
                                     @ViewBuilder content: @escaping () -> Content) -> some View {
        #if os(iOS)
        fullScreenCover(isPresented: isPresented, onDismiss: onDismiss) {
            content().presentationBackground(.ultraThinMaterial)
        }
        #else
        sheet(isPresented: isPresented, onDismiss: onDismiss, content: content)
        #endif
    }
}
