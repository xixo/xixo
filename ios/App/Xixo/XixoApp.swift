import SwiftUI
import XixoUI

@main
struct XixoApp: App {
    @UIApplicationDelegateAdaptor(XixoAppDelegate.self) private var delegate

    var body: some Scene {
        XixoScene()
    }
}
