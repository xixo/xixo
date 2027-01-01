import SwiftUI
import WebKit
import XixoKit

struct EmailReader: View {
    let id: String
    let connection: Connection

    @State private var message: Operations.EmailMessage?
    @State private var remote = false
    @State private var failure: String?
    @State private var height: CGFloat = 240

    var body: some View {
        Section {
            if let message {
                if message.remoteImages > 0, !remote {
                    HStack {
                        Text(message.remoteImages == 1
                             ? "This email has 1 image on the web. The sender can see when you load it."
                             : "This email has \(message.remoteImages) images on the web. The sender can see when you load them.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Show images") { remote = true }
                            .buttonStyle(.bordered)
                    }
                }
                MessagePage(html: message.html, height: $height)
                    .frame(height: height)
                    .listRowInsets(EdgeInsets())
            } else if let failure {
                Text(failure).foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        }
        .task(id: remote) { await load() }
    }

    private func load() async {
        do {
            message = try await connection.run(Operations.emailMessage, .init(id: id, remoteImages: remote)).feed?.message
            failure = nil
        } catch is CancellationError {
        } catch {
            failure = error.localizedDescription
        }
    }
}

@MainActor
private final class MessageNavigator: NSObject, WKNavigationDelegate {
    var measured: (CGFloat) -> Void = { _ in }
    var shown: String?

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard action.navigationType == .other, action.request.url?.absoluteString == "about:blank" else {
            if action.navigationType == .linkActivated, let url = action.request.url,
               ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") {
                Self.open(url)
            }
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.evaluateJavaScript(Self.fitted) { [weak self] found, _ in
            if let tall = found as? Double { self?.measured(CGFloat(tall)) }
        }
    }

    private static let fitted = """
    (function () {
      var page = document.documentElement
      var body = document.body
      var wide = page.clientWidth
      if (page.scrollWidth > wide + 1) {
        body.style.boxSizing = 'border-box'
        body.style.width = wide + 'px'
        body.style.zoom = wide / page.scrollWidth
      }
      return page.scrollHeight
    })()
    """

    private static func open(_ url: URL) {
        #if os(iOS)
        Browser.shared.open(url)
        #else
        NSWorkspace.shared.open(url)
        #endif
    }
}

@MainActor
private struct MessagePage {
    let html: String
    @Binding var height: CGFloat

    func makeCoordinator() -> MessageNavigator { MessageNavigator() }

    func made(_ navigator: MessageNavigator) -> WKWebView {
        let settings = WKWebViewConfiguration()
        settings.defaultWebpagePreferences.allowsContentJavaScript = false
        settings.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: settings)
        view.navigationDelegate = navigator
        #if os(iOS)
        view.scrollView.isScrollEnabled = false
        view.isOpaque = false
        #endif
        return view
    }

    func show(_ view: WKWebView, _ navigator: MessageNavigator) {
        navigator.measured = { tall in
            height = max(120, tall)
        }
        guard navigator.shown != html else { return }
        navigator.shown = html
        view.loadHTMLString(html, baseURL: nil)
    }
}

#if os(iOS)
extension MessagePage: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView { made(context.coordinator) }
    func updateUIView(_ view: WKWebView, context: Context) { show(view, context.coordinator) }
}
#else
extension MessagePage: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView { made(context.coordinator) }
    func updateNSView(_ view: WKWebView, context: Context) { show(view, context.coordinator) }
}
#endif
