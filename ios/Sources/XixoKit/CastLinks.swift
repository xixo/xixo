import Foundation

public struct CastLink: Decodable, Sendable {
    public let path: String
    public let url: String
    public let contentType: String
}

public struct CastLinksResult: Decodable, Sendable {
    public let castLinks: [CastLink]
}

public struct PathsVariables: Encodable, Sendable {
    public var paths: [String]

    public init(paths: [String]) { self.paths = paths }
}

extension Operations {
    public static let castLinks = Operation<PathsVariables, CastLinksResult>(name: "CastLinks", document: """
    query CastLinks($paths: [String!]!) { castLinks(paths: $paths) { path url contentType } }
    """)
}
