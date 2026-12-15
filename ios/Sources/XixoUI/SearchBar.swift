import SwiftUI
import XixoKit

struct SearchBar: View {
    @Binding var text: String
    @Binding var open: Bool
    let submit: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search or ask", text: $text)
                    .focused($focused)
                    .submitLabel(Prompt.reads(text) ? .send : .search)
                    .onSubmit(submit)
                    .plainTyping()
                if !text.isEmpty {
                    Button { text = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear text")
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 48)
            .contentShape(Capsule())
            .onTapGesture { focused = true }
            .glass(in: Capsule())

            if open {
                Button { open = false } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.primary)
                        .frame(width: 48, height: 48)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .glass(in: Circle())
                .accessibilityLabel("Show results")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .animation(.snappy, value: open)
        .onChange(of: focused) { _, now in if now { open = true } }
        .onChange(of: open) { _, now in focused = now }
    }
}
