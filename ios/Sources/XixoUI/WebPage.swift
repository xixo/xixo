import SwiftUI
#if os(iOS)
import SafariServices

struct WebPage: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let configuration = SFSafariViewController.Configuration()
        configuration.barCollapsingEnabled = true
        let controller = SFSafariViewController(url: url, configuration: configuration)
        controller.dismissButtonStyle = .close
        controller.preferredControlTintColor = UIColor(named: "AccentColor")
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
#endif

enum Pages: String, CaseIterable, Identifiable {
    case resources = "settings/resources"
    case settings
    case home = ""

    var id: String { rawValue }

    var label: String {
        switch self {
        case .resources: "Resources"
        case .settings: "Settings"
        case .home: "Open xixo"
        }
    }

    var symbol: String {
        switch self {
        case .resources: "externaldrive.connected.to.line.below"
        case .settings: "gearshape"
        case .home: "safari"
        }
    }

    func url(at origin: URL) -> URL {
        rawValue.isEmpty ? origin : origin.appending(path: rawValue)
    }
}

struct PageLinks: View {
    @Binding var opened: Pages?

    var body: some View {
        ForEach(Pages.allCases) { page in
            Button { opened = page } label: {
                Label(page.label, systemImage: page.symbol)
            }
        }
    }
}

extension View {
    func webPages(_ opened: Binding<Pages?>, at origin: URL) -> some View {
        #if os(iOS)
        fullScreenCover(item: opened) { page in
            WebPage(url: page.url(at: origin))
                .ignoresSafeArea()
        }
        #else
        self
        #endif
    }
}
