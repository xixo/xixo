import LocalAuthentication
import SwiftUI
#if os(iOS)
import UIKit
#endif

@MainActor
@Observable
final class AppLock {
    static let shared = AppLock()
    static let grace: TimeInterval = 60
    private static let key = "appLock"

    private(set) var on: Bool
    private(set) var locked: Bool
    private(set) var checking = false
    private(set) var failure: String?
    private var leftAt: Date?

    private init() {
        let on = UserDefaults.standard.bool(forKey: Self.key)
        self.on = on
        locked = on
    }

    var method: String {
        switch Self.biometry {
        case .faceID: "Face ID"
        case .touchID: "Touch ID"
        case .opticID: "Optic ID"
        default: "passcode"
        }
    }

    var symbol: String {
        switch Self.biometry {
        case .faceID: "faceid"
        case .touchID: "touchid"
        case .opticID: "opticid"
        default: "lock.fill"
        }
    }

    private static var biometry: LABiometryType {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return context.biometryType
    }

    func turn(_ wanted: Bool) async {
        guard wanted != on else { return }
        guard await prove(wanted ? "Lock xixo when you leave it" : "Stop locking xixo") else { return }
        on = wanted
        locked = false
        UserDefaults.standard.set(wanted, forKey: Self.key)
    }

    func left() {
        if on, leftAt == nil { leftAt = .now }
    }

    func returned() async {
        guard on else { return }
        if let leftAt, Date.now.timeIntervalSince(leftAt) >= Self.grace { locked = true }
        leftAt = nil
        await unlock()
    }

    func unlock() async {
        guard locked, !checking else { return }
        if await prove("Unlock xixo") { locked = false }
    }

    private func prove(_ reason: String) async -> Bool {
        checking = true
        defer { checking = false }

        let context = LAContext()
        var problem: NSError?

        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &problem) else {
            if problem?.code == LAError.passcodeNotSet.rawValue {
                if on {
                    on = false
                    UserDefaults.standard.set(false, forKey: Self.key)
                    failure = nil
                    return true
                }
                failure = "Set a passcode on this device to lock xixo."
            } else {
                failure = problem?.localizedDescription ?? "This device cannot check who is using it."
            }
            return false
        }

        do {
            try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
            failure = nil
            return true
        } catch let error as LAError where [.userCancel, .systemCancel, .appCancel].contains(error.code) {
            return false
        } catch {
            failure = error.localizedDescription
            return false
        }
    }
}

struct LockCover: View {
    let lock: AppLock
    let asleep: Bool

    var body: some View {
        ZStack {
            Rectangle().fill(.background).ignoresSafeArea()

            VStack(spacing: 20) {
                Image(systemName: lock.locked ? lock.symbol : "lock.fill")
                    .font(.system(size: 56, weight: .light))
                    .foregroundStyle(.secondary)

                if lock.locked {
                    Text("xixo is locked").font(.title3.weight(.semibold))

                    if !asleep {
                        Button("Unlock with \(lock.method)") { Task { await lock.unlock() } }
                            .buttonStyle(.borderedProminent)
                            .disabled(lock.checking)
                    }

                    if let failure = lock.failure {
                        Text(failure)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                }
            }
        }
    }
}

struct LockToggle: View {
    let lock = AppLock.shared

    var body: some View {
        Section {
            Toggle("Lock with \(lock.method)", isOn: Binding(get: { lock.on }, set: { on in Task { await lock.turn(on) } }))
                .disabled(lock.checking)
            if let failure = lock.failure, !lock.locked {
                Text(failure).font(.footnote).foregroundStyle(.red)
            }
        } header: {
            Text("Privacy")
        } footer: {
            Text("xixo asks for \(lock.method) when it opens, and when you come back after a minute away. Its screen stays hidden in the app switcher. Phone sync keeps running while it is locked.")
        }
    }
}

#if os(iOS)
@MainActor
final class LockWindow {
    static let shared = LockWindow()
    private var window: UIWindow?

    func show(_ covered: Bool, asleep: Bool) {
        if window == nil {
            guard covered, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
            let window = UIWindow(windowScene: scene)
            window.windowLevel = .alert + 1
            window.backgroundColor = .clear
            self.window = window
        }
        window?.rootViewController = covered ? UIHostingController(rootView: LockCover(lock: .shared, asleep: asleep)) : nil
        window?.isHidden = !covered
    }
}
#endif
