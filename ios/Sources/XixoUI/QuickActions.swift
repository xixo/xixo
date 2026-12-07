#if os(iOS)
import SwiftUI
import UIKit

@MainActor
@Observable
final class Launch {
    static let shared = Launch()

    var route: Route?

    func take(_ item: UIApplicationShortcutItem) -> Bool {
        guard let url = URL(string: item.type), let route = Route(url: url) else { return false }
        self.route = route
        return true
    }
}

public final class XixoAppDelegate: NSObject, UIApplicationDelegate {
    public func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        PhoneSync.register()
        return true
    }

    public func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                            options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem { _ = Launch.shared.take(item) }

        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = QuickActionScene.self
        return configuration
    }
}

final class QuickActionScene: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem) async -> Bool {
        Launch.shared.take(shortcutItem)
    }
}
#endif
