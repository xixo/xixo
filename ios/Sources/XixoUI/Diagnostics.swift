#if os(iOS)
import Foundation
import MetricKit
import XixoKit

final class Diagnostics: NSObject, MXMetricManagerSubscriber, Sendable {
    static let shared = Diagnostics()

    func start() {
        MXMetricManager.shared.add(self)
    }

    nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let app = Bundle.main.object(forInfoDictionaryKey: "CFBundleExecutable") as? String ?? "Xixo"

        for payload in payloads {
            for crash in payload.crashDiagnostics ?? [] {
                let codes = [crash.exceptionType, crash.exceptionCode].compactMap { $0?.stringValue }.joined(separator: ", code ")
                Reports.shared.add(AppReport(errorClass: CrashTree.name(signal: crash.signal?.intValue),
                                             message: "The app closed itself: exception \(codes)",
                                             stack: CrashTree.frames(in: crash.callStackTree.jsonRepresentation(), app: app),
                                             version: Self.version(of: crash), at: payload.timeStampEnd))
            }
            for hang in payload.hangDiagnostics ?? [] {
                let seconds = Int(hang.hangDuration.converted(to: .seconds).value.rounded())
                Reports.shared.add(AppReport(errorClass: "Hang", message: "The app did not respond for \(seconds) seconds",
                                             stack: CrashTree.frames(in: hang.callStackTree.jsonRepresentation(), app: app),
                                             version: Self.version(of: hang), at: payload.timeStampEnd))
            }
        }
    }

    private nonisolated static func version(of held: MXDiagnostic) -> String {
        "\(held.applicationVersion)+\(held.metaData.applicationBuildVersion)"
    }
}
#endif
