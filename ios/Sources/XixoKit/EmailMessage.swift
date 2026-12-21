import Foundation

extension Operations {
    public struct EmailMessageVariables: Encodable, Sendable {
        public var id: String
        public var remoteImages: Bool

        public init(id: String, remoteImages: Bool) {
            self.id = id
            self.remoteImages = remoteImages
        }
    }

    public struct EmailMessage: Decodable, Equatable, Sendable {
        public let html: String
        public let remoteImages: Int
    }

    public struct EmailMessageResult: Decodable, Sendable {
        public struct Held: Decodable, Sendable {
            public let message: EmailMessage?
        }

        public let feed: Held?
    }

    public static let emailMessage = Operation<EmailMessageVariables, EmailMessageResult>(name: "EmailMessage", document: """
    query EmailMessage($id: ID!, $remoteImages: Boolean) {
      feed(id: $id) { id message(remoteImages: $remoteImages) { html remoteImages } }
    }
    """)
}
