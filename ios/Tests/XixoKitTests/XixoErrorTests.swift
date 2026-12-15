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
