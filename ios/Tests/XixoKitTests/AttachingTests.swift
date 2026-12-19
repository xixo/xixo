import Foundation
import Testing
@testable import XixoKit

@Suite struct AttachingTests {
    static let kind = """
    {"type":"imap","label":"Mailbox","blurb":"Mail.","names":"A name","delegated":false,"routable":true,"fields":[
      {"name":"port","label":"Port","kind":"integer","required":true,"secret":false,"value":"143","help":null,"placeholder":null,"options":null,"shownWhen":null},
      {"name":"ssl","label":"TLS","kind":"boolean","required":false,"secret":false,"value":"true","help":null,"placeholder":null,"options":null,"shownWhen":null},
      {"name":"skip","label":"Skip","kind":"list","required":false,"secret":false,"value":null,"help":null,"placeholder":null,"options":null,"shownWhen":null},
      {"name":"password","label":"Password","kind":"string","required":true,"secret":true,"value":null,"help":null,"placeholder":null,"options":null,
       "shownWhen":[{"field":"ssl","values":["true"]}]}]}
    """

    private func read() throws -> ResourceKind {
        try GraphQLJSON.decoder.decode(ResourceKind.self, from: Data(Self.kind.utf8))
    }

    @Test func aNewFormStartsWithTheDefaultsAndAsksForWhatIsMissing() throws {
        let kind = try read()
        let typed = kind.seeded()

        #expect(typed["port"] == .text("143"))
        #expect(typed["ssl"] == .flag(true))
        #expect(kind.missing(typed).map(\.name) == ["password"])
    }

    @Test func aFieldIsAskedAndSentOnlyWhileItsConditionHolds() throws {
        let kind = try read()
        var typed = kind.seeded()
        typed["ssl"] = .flag(false)

        #expect(!kind.asked(typed).map(\.name).contains("password"))
        #expect(kind.answers(typed)["password"] == nil)
        #expect(kind.missing(typed).isEmpty)
    }

    @Test func changingAResourceKeepsItsSettingsAndNeverShowsASecret() throws {
        let kind = try read()
        let resource = try GraphQLJSON.decoder.decode(Resource.self, from: Data(AdminTests.resource.utf8))
        let typed = kind.seeded(from: resource)

        #expect(typed["port"] == .text("993"))
        #expect(typed["skip"] == .text("a\nb"))
        #expect(typed["password"] == .text(""))
        #expect(kind.missing(typed, kept: resource.heldCredentials).isEmpty)
    }
}
