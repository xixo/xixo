import SwiftUI

struct NoteEditor: View {
    @Binding var title: String
    @Binding var text: String
    let cancel: () -> Void
    let keep: () -> Void

    @FocusState private var focus: Field?
    @State private var started = Date.now

    enum Field { case title, body }

    private var empty: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var words: Int {
        text.split(whereSeparator: \.isWhitespace).count
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 6) {
                TextField("Title", text: $title, axis: .vertical)
                    .font(.title.bold())
                    .lineLimit(1...3)
                    .focused($focus, equals: .title)
                    .submitLabel(.next)
                    .onSubmit { focus = .body }
                    .onChange(of: title) { _, typed in
                        guard typed.contains("\n") else { return }
                        title = typed.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
                        focus = .body
                    }

                Text(started.formatted(date: .abbreviated, time: .shortened))
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                ZStack(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("Write a note")
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $text)
                        .focused($focus, equals: .body)
                        .scrollContentBackground(.hidden)
                }
                .font(.body)
                .padding(.horizontal, -5)
                .padding(.top, 6)
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .tint(AddChoice.note.tint)
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: cancel)
                }
                ToolbarItem(placement: .principal) {
                    if !empty {
                        Text(words == 1 ? "1 word" : "\(words.formatted()) words")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Keep", action: keep)
                        .fontWeight(.semibold)
                        .disabled(empty)
                }
            }
            .task { focus = .body }
        }
    }
}
