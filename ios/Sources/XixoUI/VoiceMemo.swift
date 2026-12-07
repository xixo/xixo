#if os(iOS)
import AVFoundation
import SwiftUI

struct VoiceMemo: View {
    let done: () -> Void

    @State private var recorder: AVAudioRecorder?
    @State private var started: Date?
    @State private var refused = false
    @State private var file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".m4a")

    var body: some View {
        NavigationStack {
            VStack(spacing: 32) {
                Spacer()

                if let started {
                    TimelineView(.periodic(from: started, by: 0.5)) { context in
                        Text(Duration.seconds(context.date.timeIntervalSince(started)).formatted(.time(pattern: .minuteSecond)))
                            .font(.system(size: 56, weight: .light, design: .rounded).monospacedDigit())
                    }
                } else {
                    Text("0:00")
                        .font(.system(size: 56, weight: .light, design: .rounded).monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Button {
                    started == nil ? start() : finish()
                } label: {
                    ZStack {
                        Circle().stroke(.secondary, lineWidth: 4).frame(width: 84, height: 84)
                        if started == nil {
                            Circle().fill(.red).frame(width: 68, height: 68)
                        } else {
                            RoundedRectangle(cornerRadius: 8).fill(.red).frame(width: 34, height: 34)
                        }
                    }
                }
                .accessibilityLabel(started == nil ? "Record" : "Stop and keep")
                .disabled(refused)

                Text(refused ? "Allow xixo to use the microphone in Settings to record." :
                        started == nil ? "The memo syncs to xixo when you stop." : "Recording")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Spacer()
            }
            .frame(maxWidth: .infinity)
            .navigationTitle("Voice memo")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        recorder?.stop()
                        recorder?.deleteRecording()
                        done()
                    }
                }
            }
        }
        .task { start() }
    }

    private func start() {
        guard recorder == nil else { return }

        Task {
            guard await AVAudioApplication.requestRecordPermission() else {
                refused = true
                return
            }

            do {
                let audio = AVAudioSession.sharedInstance()
                try audio.setCategory(.record, mode: .default)
                try audio.setActive(true)

                let made = try AVAudioRecorder(url: file, settings: [
                    AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                    AVSampleRateKey: 44_100,
                    AVNumberOfChannelsKey: 1,
                    AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
                ])
                guard made.record() else { return }
                recorder = made
                started = .now
            } catch {
                refused = true
            }
        }
    }

    private func finish() {
        recorder?.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        let name = "Voice Memo \(Self.stamp()).m4a"
        PhoneSync.shared.keep(memo: file, named: name)
        done()
    }

    static func stamp(at date: Date = .now) -> String {
        date.formatted(.iso8601.year().month().day().dateSeparator(.dash).time(includingFractionalSeconds: false).timeSeparator(.omitted))
            .replacingOccurrences(of: "T", with: " ")
    }
}
#endif
