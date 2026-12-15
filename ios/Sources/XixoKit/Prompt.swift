import Foundation

public enum Prompt {
    static let openers: Set<String> = [
        "what", "whats", "what's", "who", "whose", "when", "where", "why", "how", "which",
        "is", "are", "was", "were", "do", "does", "did", "can", "could", "should", "would", "will",
        "have", "has", "am",
        "add", "put", "remind", "remove", "check", "show", "find", "list", "tell", "give",
        "summarize", "summarise", "sum", "compare", "explain", "make", "write", "plan", "help",
        "please", "translate", "describe",
    ]

    static let longest = 6

    public static func reads(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if trimmed.hasSuffix("?") { return true }

        let words = trimmed.lowercased().split(whereSeparator: { $0.isWhitespace })
        guard words.count > 1, let first = words.first else { return false }

        return openers.contains(first.trimmingCharacters(in: .punctuationCharacters).replacingOccurrences(of: "\u{2019}", with: "'"))
            || words.count >= longest
    }
}
