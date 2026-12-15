import Testing
@testable import XixoKit

struct PromptTests {
    @Test func questionsAndRequestsGoToAsk() {
        for text in [
            "What did I save this week?",
            "add milk to my groceries list",
            "Remind me to call the plumber",
            "how much did I spend on coffee",
            "Show my receipts from October",
            "is the passport renewal due",
            "sum up the lease in three points",
            "where is my passport",
            "the invoice from the plumber in march last year",
        ] {
            #expect(Prompt.reads(text), "\(text)")
        }
    }

    @Test func searchWordsStaySearches() {
        for text in ["", "  ", "receipt", "plumber invoice", "tax 2025 pdf", "list", "add", "beach photos july"] {
            #expect(!Prompt.reads(text), "\(text)")
        }
    }
}
