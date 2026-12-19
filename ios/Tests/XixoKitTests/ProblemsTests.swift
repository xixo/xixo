import Foundation
import Testing
@testable import XixoKit

@Suite struct ProblemsTests {
    static func problem(_ kind: String, times: Int, closed: String = "null") -> String {
        """
        {"id":"1","kind":"\(kind)","title":"KeyError in Thing#go","cause":null,"advice":null,"explainedBy":null,"errorClass":null,
         "message":null,"place":null,"version":null,"times":\(times),"firstAt":"2026-12-19T10:00:00Z","lastAt":"2026-12-19T11:58:00Z","closedAt":\(closed)}
        """
    }

    static func read(_ json: String) throws -> Problem {
        try GraphQLJSON.decoder.decode(Problem.self, from: Data(json.utf8))
    }

    @Test func aProblemSaysHowOftenAndWhen() throws {
        let now = ISO8601DateFormatter().date(from: "2026-12-19T12:00:00Z")!
        let english = Locale(identifier: "en_US")

        #expect(try Self.read(Self.problem("error", times: 18000)).told(at: now, locale: english) == "18,000 times, last 2 minutes ago")
        #expect(try Self.read(Self.problem("error", times: 1)).told(at: now, locale: english) == "2 minutes ago")
        #expect(try Self.read(Self.problem("check", times: 2)).told(at: now, locale: english) == "Started 2 hours ago")
        #expect(try Self.read(Self.problem("error", times: 3, closed: "\"2026-12-19T11:00:00Z\"")).told(at: now, locale: english)
            == "Closed 1 hour ago")
    }

    @Test func onlyAnAdministratorHasACount() throws {
        let member = try GraphQLJSON.decoder.decode(Operations.ProblemCount.self, from: Data(#"{"administrator":false,"problems":null}"#.utf8))
        let administrator = try GraphQLJSON.decoder.decode(Operations.ProblemCount.self, from: Data(#"{"administrator":true,"problems":[]}"#.utf8))

        #expect(member.open == nil)
        #expect(administrator.open == 0)
    }
}
