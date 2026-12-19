import Foundation

public struct CastLink: Decodable, Sendable {
    public let path: String
    public let url: String
    public let contentType: String
}

public struct CastLinksResult: Decodable, Sendable {
    public struct Made: Decodable, Sendable { public let links: [CastLink] }
    public let castLinks: Made
}

public struct PathsVariables: Encodable, Sendable {
    public var paths: [String]

    public init(paths: [String]) { self.paths = paths }
}

extension Operations {
    public static let castLinks = Operation<PathsVariables, CastLinksResult>(name: "CastLinks", document: """
    mutation CastLinks($paths: [String!]!) { castLinks(input: { paths: $paths }) { links { path url contentType } } }
    """)
}
