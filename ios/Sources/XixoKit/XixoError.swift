import Foundation

public enum XixoError: Error, LocalizedError, Equatable, Sendable {
    case invalidAddress(String)
    case notXixo(URL)
    case noPlace(URL)
    case loginGone(URL)
    case foundingRefused(String)
    case unexpectedStatus(Int, String)
    case graphQL([String])
    case decoding(String)
    case noData

    public static func words(_ body: String) -> String? {
        let said = body.trimmingCharacters(in: .whitespacesAndNewlines)

        return said.isEmpty || said.hasPrefix("<") ? nil : said
    }

    public var errorDescription: String? {
        switch self {
        case .invalidAddress(let typed):
            return "\(typed) is not an address. Enter the address of your xixo, such as xixo.example.com."
        case .noPlace(let origin):
            return "You have no xixo at \(Address.display(origin)) yet."
        case .foundingRefused(let told):
            return told
        case .loginGone(let origin):
            return "The sign-in for \(Address.display(origin)) is gone. Sign in again."
        case .notXixo(let origin):
            return "No xixo answers at \(origin.absoluteString). Check the address."
        case .unexpectedStatus(let status, let body):
            if status >= 500 {
                return "xixo had a problem and could not answer (error \(status)). Try again in a moment."
            }
            guard let said = Self.words(body), said.count <= 200 else {
                return "xixo could not answer (error \(status))."
            }
            return "xixo could not answer (error \(status)). \(said)"
        case .graphQL(let messages):
            var seen: Set<String> = []
            return messages.filter { seen.insert($0).inserted }.joined(separator: " ")
        case .decoding(let what):
            return "xixo's answer could not be read. \(what)"
        case .noData:
            return "xixo answered without data."
        }
    }
}

public extension Error {
    var syncStopped: String {
        if isCancellation || self is URLError { return "xixo did not answer. Syncing tries it again." }
        if case .unexpectedStatus(403, _)? = self as? XixoError { return "This account cannot add files to this xixo. Ask an administrator of this xixo." }
        return localizedDescription
    }

    var isCancellation: Bool {
        if self is CancellationError { return true }
        if let failure = self as? URLError, failure.code == .cancelled { return true }
        return false
    }
}
