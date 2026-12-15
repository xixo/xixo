import Foundation
import Testing
@testable import XixoKit

struct StatusWordingTests {
    @Test func aServerErrorSaysSoInPlainWords() {
        let said = XixoError.unexpectedStatus(500, "<!DOCTYPE html><html>").errorDescription ?? ""
        #expect(said == "xixo had a problem and could not answer (error 500). Try again in a moment.")
    }

    @Test func aShortPlainReasonIsKeptAndAPageIsNot() {
        #expect(XixoError.unexpectedStatus(403, "Your token has expired.").errorDescription
            == "xixo could not answer (error 403). Your token has expired.")
        #expect(XixoError.unexpectedStatus(404, "<html>missing</html>").errorDescription
            == "xixo could not answer (error 404).")
    }
}

struct AnalysisOutcomeTests {
    func analysis(_ status: String, error: String? = nil) -> Analysis {
        let json = #"{"id":"1","status":"\#(status)","error":\#(error.map { "\"\($0)\"" } ?? "null"),"drewOn":[]}"#
        return try! JSONDecoder().decode(Analysis.self, from: Data(json.utf8))
    }

    @Test func aPassedDeadlineIsAnUnansweredQuestion() {
        #expect(analysis("cancelled", error: "deadline passed").ranOutOfTime)
        #expect(analysis("cancelled", error: "deadline passed").unanswered)
        #expect(analysis("failed", error: "model down").unanswered)
    }

    @Test func aPlainCancelIsNotAFailure() {
        #expect(!analysis("cancelled").unanswered)
        #expect(!analysis("done").unanswered)
    }
}
