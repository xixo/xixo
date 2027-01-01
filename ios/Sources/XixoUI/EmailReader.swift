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
                MessagePage(html: message.html, height: $height)
                    .frame(height: height)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.white)
                    .overlay(alignment: .topTrailing) {
                        if message.remoteImages > 0, !remote {
                            Button { remote = true } label: {
                                Image(systemName: "photo")
                                    .font(.footnote.weight(.semibold))
                                    .frame(width: 32, height: 32)
                                    .background(.regularMaterial, in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Show images")
                            .padding(8)
                        }
                    }
            } else if let failure {
                Text(failure).foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        }
        .edgeToEdge()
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

private extension View {
    @ViewBuilder
    func edgeToEdge() -> some View {
        #if os(iOS)
        if #available(iOS 26, *) {
            listSectionMargins(.horizontal, 0)
        } else {
            self
        }
        #else
        self
        #endif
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
      var full = page.scrollWidth
      if (full <= wide + 1) return page.scrollHeight
      var scale = wide / (full + parseFloat(getComputedStyle(body).paddingLeft))
      body.style.boxSizing = 'border-box'
      body.style.width = wide + 'px'
      body.style.transformOrigin = '0 0'
      body.style.transform = 'scale(' + scale + ')'
      var tall = Math.ceil(Math.max(body.scrollHeight, body.offsetHeight) * scale)
      page.style.height = tall + 'px'
      page.style.overflow = 'hidden'
      return tall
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
