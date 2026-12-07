import AppIntents
import XixoKit

enum IntentFailure: Error, CustomLocalizedStringResourceConvertible {
    case signedOut
    case refused(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .signedOut: "Open xixo and sign in first."
        case .refused(let why): "\(why)"
        }
    }
}

struct AskXixo: AppIntent {
    static let title: LocalizedStringResource = "Ask xixo"
    static let description = IntentDescription("Asks your catalog a question and answers from what it holds.")

    @Parameter(title: "Question", requestValueDialog: "What do you want to ask?")
    var question: String

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        guard let connection = Connection.restore() else { throw IntentFailure.signedOut }

        var latest = try await connection.run(Operations.ask, .init(question: question)).askCatalog.analysis

        for _ in 0..<40 where !latest.isSettled && !latest.isWaiting {
            try await Task.sleep(for: .seconds(1.5))
            latest = try await connection.run(Operations.analysis, .init(id: latest.id)).analysis ?? latest
        }

        let said: String
        if let answer = latest.said, !answer.isEmpty {
            said = answer
        } else if latest.status == "failed" {
            said = latest.error ?? "xixo could not answer."
        } else {
            said = "xixo is still working on it. The answer appears in the Ask tab."
        }

        return .result(value: said, dialog: "\(said)")
    }
}

struct AddNoteToXixo: AppIntent {
    static let title: LocalizedStringResource = "Add a note to xixo"
    static let description = IntentDescription("Keeps a note in your catalog.")

    @Parameter(title: "Note", requestValueDialog: "What should the note say?")
    var text: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let connection = Connection.restore() else { throw IntentFailure.signedOut }

        let shared = try await connection.share(Outgoing(text: text))
        if shared.failed { throw IntentFailure.refused(shared.told) }

        return .result(dialog: "\(shared.told)")
    }
}

struct KeepLinkInXixo: AppIntent {
    static let title: LocalizedStringResource = "Keep a link in xixo"
    static let description = IntentDescription("Keeps a web page or a file at an address in your catalog.")

    @Parameter(title: "Link")
    var url: URL

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let connection = Connection.restore() else { throw IntentFailure.signedOut }

        let shared = try await connection.share(Outgoing(url: url))
        if shared.failed { throw IntentFailure.refused(shared.told) }

        return .result(dialog: "\(shared.told)")
    }
}

struct XixoShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AskXixo(), phrases: ["Ask \(.applicationName)", "Ask \(.applicationName) a question"],
                    shortTitle: "Ask", systemImageName: "sparkles")
        AppShortcut(intent: AddNoteToXixo(), phrases: ["Add a note to \(.applicationName)", "Note in \(.applicationName)"],
                    shortTitle: "Add a note", systemImageName: "note.text")
        AppShortcut(intent: KeepLinkInXixo(), phrases: ["Keep a link in \(.applicationName)"],
                    shortTitle: "Keep a link", systemImageName: "link")
    }
}
