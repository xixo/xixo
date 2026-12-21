import Foundation

extension Operations {
    public struct SnapshotVariables: Encodable, Sendable {
        public var url: String

        public init(url: String) {
            self.url = url
        }
    }

    public struct SnapshotResult: Decodable, Sendable {
        public struct Kept: Decodable, Sendable {
            public struct Run: Decodable, Sendable {
                public let id: String
            }

            public let run: Run
        }

        public let snapshotUrl: Kept
    }

    public static let snapshotUrl = Operation<SnapshotVariables, SnapshotResult>(name: "SnapshotUrl", document: """
    mutation SnapshotUrl($url: String!) { snapshotUrl(input: { url: $url }) { run { id } } }
    """)
}
