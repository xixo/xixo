import CryptoKit
import Foundation
import Masks

public struct AppReport: Codable, Sendable, Equatable {
    public struct Frame: Codable, Sendable, Equatable {
        public var file: String
        public var function: String?

        public init(file: String, function: String? = nil) {
            self.file = file
            self.function = function
        }
    }

    public var source = "ios"
    public var errorClass: String
    public var message: String
    public var stack: [Frame]
    public var version: String
    public var screen: String?
    public var platform: String
    public var times: Int
    public var firstAt: String
    public var lastAt: String

    public init(errorClass: String, message: String, stack: [Frame] = [], version: String = Build.version, screen: String? = nil,
                platform: String = Build.platform, at: Date = .now) {
        self.errorClass = errorClass
        self.message = message
        self.stack = stack
        self.version = version
        self.screen = screen
        self.platform = platform
        times = 1
        firstAt = at.ISO8601Format()
        lastAt = firstAt
    }

    var key: String {
        let parts = [errorClass, screen ?? "", version, stack.first.map { $0.file + ($0.function ?? "") } ?? message]
        return SHA256.hash(data: Data(parts.joined(separator: "|").utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }
}

public enum Build {
    public static var version: String {
        let held = Bundle.main.infoDictionary
        let named = held?["CFBundleShortVersionString"] as? String ?? "0"
        return "\(named)+\(held?["CFBundleVersion"] as? String ?? "0")"
    }

    public static var platform: String {
        #if os(iOS)
        "iOS \(ProcessInfo.processInfo.operatingSystemVersion.majorVersion), \(model)"
        #else
        "macOS \(ProcessInfo.processInfo.operatingSystemVersion.majorVersion)"
        #endif
    }

    static var model: String {
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: &system.machine) { held in
            String(decoding: held.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}

public final class Reports: Sendable {
    public static let most = 50
    static let batch = 20

    #if os(iOS)
    public static let group = "group.network.xixo.app"
    public static let shared = Reports(folder: (FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
                                                ?? .applicationSupportDirectory).appending(path: "reports"))
    #else
    public static let shared = Reports(folder: nil)
    #endif

    private let folder: URL?
    private let lock = NSLock()

    public init(folder: URL?) {
        self.folder = folder
    }

    public func caught(_ error: Error, doing: String, screen: String? = nil) {
        guard Self.worthTelling(error) else { return }

        let (name, said) = Self.told(error)
        add(AppReport(errorClass: name, message: "\(doing): \(said)", screen: screen))
    }

    public func add(_ report: AppReport) {
        guard let folder else { return }

        lock.withLock {
            let file = folder.appending(path: "\(report.key).json")
            var kept = report

            if let held = read(file) {
                kept.times += held.times
                kept.firstAt = held.firstAt
            } else if files().count >= Self.most {
                return
            }

            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? JSONEncoder().encode(kept).write(to: file, options: .atomic)
        }
    }

    public var waiting: [AppReport] {
        lock.withLock { files().compactMap(read) }
    }

    public func send(through connection: Connection) async {
        while !Task.isCancelled {
            let held = lock.withLock { files().prefix(Self.batch).compactMap { file in read(file).map { (file, $0) } } }
            guard !held.isEmpty,
                  let taken = try? await connection.run(Operations.reportProblems, .init(reports: held.map(\.1))).reportProblems.taken,
                  taken > 0
            else { return }

            lock.withLock {
                for (file, sent) in held.prefix(taken) {
                    guard var left = read(file) else { continue }
                    left.times -= sent.times
                    if left.times > 0 {
                        left.firstAt = left.lastAt
                        try? JSONEncoder().encode(left).write(to: file, options: .atomic)
                    } else {
                        try? FileManager.default.removeItem(at: file)
                    }
                }
            }

            if taken < held.count { return }
        }
    }

    public func forget() {
        guard let folder else { return }
        lock.withLock { try? FileManager.default.removeItem(at: folder) }
    }

    private func files() -> [URL] {
        guard let folder else { return [] }
        let held = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return held.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func read(_ file: URL) -> AppReport? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(AppReport.self, from: $0) }
    }

    static func worthTelling(_ error: Error) -> Bool {
        if error.isCancellation || error is URLError || error is MasksError { return false }
        if let known = error as? XixoError {
            switch known {
            case .decoding, .noData: return true
            case .invalidAddress, .notXixo, .noPlace, .loginGone, .foundingRefused, .unexpectedStatus, .graphQL: return false
            }
        }

        let failure = error as NSError
        if failure.domain == NSURLErrorDomain { return false }
        if let beneath = failure.userInfo[NSUnderlyingErrorKey] as? NSError { return worthTelling(beneath) }
        return true
    }

    static func told(_ error: Error) -> (name: String, said: String) {
        if let known = error as? XixoError {
            switch known {
            case .decoding(let what): return ("XixoError.decoding", what)
            default: return ("XixoError.noData", "xixo answered without data")
            }
        }
        if let known = error as? DecodingError { return ("DecodingError", place(of: known)) }

        let failure = error as NSError
        var said = "\(failure.domain) \(failure.code)"
        var beneath = failure.userInfo[NSUnderlyingErrorKey] as? NSError
        while let held = beneath {
            said += ", from \(held.domain) \(held.code)"
            beneath = held.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return (failure.domain.split(separator: ".").last.map(String.init) ?? "Error", said)
    }

    static func place(of error: DecodingError) -> String {
        let path = { (context: DecodingError.Context) in
            context.codingPath.map { $0.intValue == nil ? $0.stringValue : "item" }.joined(separator: ".")
        }

        switch error {
        case .typeMismatch(let type, let context): return "\(path(context)) is not a \(type)"
        case .valueNotFound(let type, let context): return "\(path(context)) is empty, and a \(type) was expected"
        case .keyNotFound(let key, let context): return "\(path(context)) has no \(key.stringValue)"
        case .dataCorrupted(let context): return "\(path(context)) could not be read"
        @unknown default: return "an answer could not be read"
        }
    }
}

extension Operations {
    public struct ReportProblemsVariables: Encodable, Sendable {
        let reports: [AppReport]
    }

    public struct ReportProblemsResult: Decodable, Sendable {
        public struct Payload: Decodable, Sendable {
            public let taken: Int
        }

        public let reportProblems: Payload
    }

    public static let reportProblems = Operation<ReportProblemsVariables, ReportProblemsResult>(name: "ReportProblems", document: """
    mutation ReportProblems($reports: [AppReportInput!]!) {
      reportProblems(input: { reports: $reports }) { taken }
    }
    """)
}
