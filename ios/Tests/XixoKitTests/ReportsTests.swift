import Foundation
import Masks
import Testing
@testable import XixoKit

@Suite struct ReportsTests {
    static func reports() -> Reports {
        Reports(folder: .temporaryDirectory.appending(path: "reports-\(UUID().uuidString)"))
    }

    static func report(_ name: String) -> AppReport {
        AppReport(errorClass: name, message: "m", version: "1.0+1", platform: "iOS 26, iPhone16,1")
    }

    @Test func repeatsAreCountedAndFiftyAreKept() {
        let reports = Self.reports()
        reports.add(Self.report("First"))
        reports.add(Self.report("First"))
        for index in 0..<60 { reports.add(Self.report("E\(index)")) }

        #expect(reports.waiting.count == Reports.most)
        #expect(reports.waiting.first { $0.errorClass == "First" }?.times == 2)

        reports.forget()
        #expect(reports.waiting.isEmpty)
    }

    @Test func whatIsPartOfNormalUseIsLeftOut() {
        let reports = Self.reports()
        let offline = NSError(domain: "AVFoundationErrorDomain", code: -11800, userInfo: [NSUnderlyingErrorKey: URLError(.notConnectedToInternet) as NSError])
        for error in [URLError(.notConnectedToInternet), CancellationError(), MasksError.signedOut, XixoError.graphQL(["no"]),
                      XixoError.unexpectedStatus(500, ""), offline] as [Error] {
            reports.caught(error, doing: "Test")
        }
        #expect(reports.waiting.isEmpty)

        reports.caught(NSError(domain: "AVFoundationErrorDomain", code: -11828, userInfo: [NSLocalizedDescriptionKey: "My Diary.mp3 cannot open"]),
                       doing: "Playback")
        #expect(reports.waiting.map(\.message) == ["Playback: AVFoundationErrorDomain -11828"])
    }

    @Test func anAnswerThatCannotBeReadNamesThePlaceAndNoValue() throws {
        do {
            _ = try GraphQLJSON.decoder.decode(Operations.ProblemCount.self, from: Data(#"{"administrator":"my diary","problems":null}"#.utf8))
            Issue.record("it was read")
        } catch let error as DecodingError {
            #expect(Reports.place(of: error) == "administrator is not a Bool")
        }
    }

    @Test func reportsWaitWhileOfflineAndGoOnceTaken() async {
        let reports = Self.reports()
        let fake = Fake()
        let connection = Connection.example(fake)
        for index in 0..<25 { reports.add(Self.report("E\(index)")) }

        fake.on("POST", "xixo.example.com/graphql") { _ in throw URLError(.notConnectedToInternet) }
        await reports.send(through: connection)
        #expect(reports.waiting.count == 25)

        fake.on("POST", "xixo.example.com/graphql") { request in
            let sent = (Fake.json(request)["variables"] as? [String: Any])?["reports"] as? [Any] ?? []
            return (200, ["data": ["reportProblems": ["taken": sent.count]]])
        }
        await reports.send(through: connection)
        #expect(reports.waiting.isEmpty)
    }

    @Test func reportsStayWhenAServerTakesNone() async {
        let reports = Self.reports()
        let fake = Fake()
        reports.add(Self.report("E"))
        fake.on("POST", "xixo.example.com/graphql") { _ in (200, ["data": ["reportProblems": ["taken": 0]]]) }
        await reports.send(through: .example(fake))
        #expect(reports.waiting.count == 1)
    }

    @Test func aCrashNamesTheBuildAndOffsets() {
        let json = """
        {"callStacks":[{"threadAttributed":false,"callStackRootFrames":[]},{"threadAttributed":true,"callStackRootFrames":[
          {"binaryName":"libswiftCore.dylib","binaryUUID":"A","offsetIntoBinaryTextSegment":16,"address":1,"subFrames":[
            {"binaryName":"Xixo","binaryUUID":"70B8-1","offsetIntoBinaryTextSegment":4660,"address":2}]}]}]}
        """
        let frames = CrashTree.frames(in: Data(json.utf8), app: "Xixo")

        #expect(frames == [.init(file: "libswiftCore.dylib", function: "0x10"), .init(file: "ios/Xixo/70B8-1", function: "0x1234")])
        #expect(CrashTree.name(signal: 5) == "Crash.SIGTRAP")
    }
}
