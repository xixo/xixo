import Foundation
import Testing
@testable import XixoKit

@Suite struct HealthTests {
    static let health = """
    {"checks":[{"name":"database","passing":true,"detail":null},{"name":"machines","passing":false,"detail":"shed is not connected."}],
     "measures":[
      {"name":"finished","label":null,"points":[{"at":"2026-12-19T10:00:00Z","value":1200},{"at":"2026-12-19T11:00:00Z","value":34}]},
      {"name":"queued","label":null,"points":[{"at":"2026-12-19T11:00:00Z","value":2}]},
      {"name":"waiting","label":null,"points":[{"at":"2026-12-19T11:00:00Z","value":3}]},
      {"name":"model_calls","label":"a","points":[{"at":"2026-12-19T11:00:00Z","value":1}]},
      {"name":"model_calls","label":"b","points":[{"at":"2026-12-19T11:00:00Z","value":3}]},
      {"name":"model_seconds","label":"a","points":[{"at":"2026-12-19T11:00:00Z","value":9}]},
      {"name":"model_seconds","label":"b","points":[{"at":"2026-12-19T11:00:00Z","value":1}]}]}
    """

    @Test func theChartsAddUp() throws {
        let health = try GraphQLJSON.decoder.decode(Health.self, from: Data(Self.health.utf8))

        #expect(health.charts.map(\.total) == [1234.formatted(), "0", "5", "3.0 s"])
        #expect(health.charts.first?.bars.count == 2)
    }

    @Test func theHeadlinePutsProblemsFirst() throws {
        let checks = try GraphQLJSON.decoder.decode(Health.self, from: Data(Self.health.utf8)).checks

        #expect(Health.headline(checks: checks, problems: 1) == "1 open problem")
        #expect(Health.headline(checks: checks, problems: 0) == "Not working: Machines")
        #expect(Health.headline(checks: Array(checks.prefix(1)), problems: 0) == "Everything is working")
    }

    @Test func aServerWithoutHealthShowsItsProblems() async throws {
        let fake = Fake()
        fake.on("POST", "xixo.example.com/graphql") { request in
            if Fake.json(request)["operationName"] as? String == "HealthNow" {
                return (200, ["errors": [["message": "Field 'health' doesn't exist on type 'Query'"]]])
            }
            let problem = try JSONSerialization.jsonObject(with: Data(ProblemsTests.problem("error", times: 2).utf8))
            return (200, ["data": ["administrator": true, "open": [problem], "closed": []]])
        }
        let held = try await Connection.example(fake).health()

        #expect(held.health == nil)
        #expect(held.open?.count == 1)
        #expect(held.open?.first?.from == nil)
    }
}
