import Foundation

public enum XixoError: Error, LocalizedError, Equatable, Sendable {
    case invalidAddress(String)
    case notXixo(URL)
    case unexpectedStatus(Int, String)
    case graphQL([String])
    case decoding(String)
    case noData

    public var errorDescription: String? {
        switch self {
        case .invalidAddress(let typed):
            return "\(typed) is not an address. Enter the address of your xixo, such as xixo.example.com."
        case .notXixo(let origin):
            return "No xixo answers at \(origin.absoluteString). Check the address."
        case .unexpectedStatus(let status, let body):
            return "xixo answered \(status). \(body)".trimmingCharacters(in: .whitespaces)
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
    var isCancellation: Bool {
        if self is CancellationError { return true }
        if let failure = self as? URLError, failure.code == .cancelled { return true }
        return false
    }
}
