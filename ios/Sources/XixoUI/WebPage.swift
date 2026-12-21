#if os(iOS)
import SwiftUI
import UIKit
import WebKit
import XixoKit

@MainActor
final class Browser {
    static let shared = Browser()

    var connection: Connection?

    func takes(_ url: URL) -> Bool {
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return false }
        guard let home = connection?.origin.host() else { return true }
        return url.host()?.lowercased() != home.lowercased()
    }

    func open(_ url: URL) {
        guard takes(url) else {
            Self.outside(url)
            return
        }

        show(url)
    }

    func browse() {
        show(nil)
    }

    private func show(_ url: URL?) {
        guard let top = Self.topmost() else {
            if let url { Self.outside(url) }
            return
        }

        let page = UIHostingController(rootView: AnyView(EmptyView()))
        page.rootView = AnyView(WebPageView(start: url, connection: connection) { [weak page] in
            page?.dismiss(animated: true)
        })
        top.present(page, animated: true)
    }

    static func outside(_ url: URL) {
        UIApplication.shared.open(url)
    }

    static func topmost() -> UIViewController? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .filter { $0.windowLevel == .normal }
        var top = (windows.first(where: \.isKeyWindow) ?? windows.first)?.rootViewController
        while let shown = top?.presentedViewController, !shown.isBeingDismissed { top = shown }
        return top
    }
}

extension View {
    func opensLinksInside() -> some View {
        environment(\.openURL, OpenURLAction { url in
            guard Browser.shared.takes(url) else { return .systemAction }
            Browser.shared.open(url)
            return .handled
        })
    }
}

@MainActor
@Observable
final class WebModel: NSObject, WKNavigationDelegate, WKUIDelegate {
    let view: WKWebView
    var title = ""
    var url: URL?
    var back = false
    var forward = false
    var progress = 0.0
    var loading = false
    var failure: String?

    private var watching: [NSKeyValueObservation] = []

    init(keepsSignIns: Bool) {
        let settings = WKWebViewConfiguration()
        settings.websiteDataStore = keepsSignIns ? .default() : .nonPersistent()
        settings.allowsInlineMediaPlayback = true
        view = WKWebView(frame: .zero, configuration: settings)
        view.allowsBackForwardNavigationGestures = true
        super.init()
        view.navigationDelegate = self
        view.uiDelegate = self
        watching = [
            view.observe(\.title) { [weak self] view, _ in Task { @MainActor in self?.title = view.title ?? "" } },
            view.observe(\.url) { [weak self] view, _ in Task { @MainActor in self?.url = view.url } },
            view.observe(\.canGoBack) { [weak self] view, _ in Task { @MainActor in self?.back = view.canGoBack } },
            view.observe(\.canGoForward) { [weak self] view, _ in Task { @MainActor in self?.forward = view.canGoForward } },
            view.observe(\.estimatedProgress) { [weak self] view, _ in Task { @MainActor in self?.progress = view.estimatedProgress } },
            view.observe(\.isLoading) { [weak self] view, _ in Task { @MainActor in self?.loading = view.isLoading } },
        ]
    }

    func load(_ url: URL) {
        failure = nil
        view.load(URLRequest(url: url))
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url, let scheme = url.scheme?.lowercased() else { return .cancel }
        if ["http", "https", "about", "blob", "data"].contains(scheme) { return .allow }
        Browser.outside(url)
        return .cancel
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.targetFrame == nil, let url = action.request.url { webView.load(URLRequest(url: url)) }
        return nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        failed(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        failed(error)
    }

    private func failed(_ error: Error) {
        let code = (error as NSError).code
        guard code != NSURLErrorCancelled, code != 102 else { return }
        failure = error.localizedDescription
    }
}

private struct WebSurface: UIViewRepresentable {
    let view: WKWebView

    func makeUIView(context: Context) -> WKWebView { view }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

struct WebPageView: View {
    let start: URL?
    let connection: Connection?
    let close: () -> Void

    @AppStorage("web.keepsSignIns") private var keepsSignIns = false
    @State private var typed = ""
    @FocusState private var typing: Bool
    @State private var model: WebModel?
    @State private var keeping = Keeping.ready

    enum Keeping: Equatable {
        case ready, working, kept
        case failed(String)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let model {
                    WebSurface(view: model.view)
                        .ignoresSafeArea(edges: .bottom)
                        .overlay(alignment: .top) {
                            if model.loading {
                                ProgressView(value: model.progress).progressViewStyle(.linear)
                            }
                        }
                        .overlay {
                            if let failure = model.failure {
                                ContentUnavailableView {
                                    Label("The page did not load", systemImage: "wifi.exclamationmark")
                                } description: {
                                    Text(failure)
                                } actions: {
                                    Button("Try again") { if let current { model.load(current) } }
                                }
                                .background(.background)
                            } else if current == nil {
                                ContentUnavailableView("Browse the web", systemImage: "safari",
                                                       description: Text("Enter an address or a search above. Keep saves a page to your xixo."))
                                    .background(.background)
                            }
                        }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .onChange(of: model?.url) { if !typing { typed = WebAddress.shown(current) } }
        .onChange(of: typing) { typed = typing ? current?.absoluteString ?? "" : WebAddress.shown(current) }
        .task(id: keepsSignIns) {
            if !keepsSignIns {
                await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
            }
            started()
        }
        .alert("The page was not kept", isPresented: Binding(get: { if case .failed = keeping { true } else { false } },
                                                            set: { if !$0 { keeping = .ready } })) {
            Button("OK", role: .cancel) {}
        } message: {
            if case .failed(let why) = keeping { Text(why) }
        }
    }

    private var current: URL? { model?.url ?? start }

    private func went() {
        guard let url = WebAddress.url(for: typed) else { return }
        typing = false
        if Browser.shared.takes(url) { model?.load(url) } else { Browser.outside(url) }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Close", systemImage: "xmark", action: close)
        }
        ToolbarItem(placement: .principal) {
            TextField("Search or enter an address", text: $typed)
                .focused($typing)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.webSearch)
                .submitLabel(.go)
                .multilineTextAlignment(typing ? .leading : .center)
                .onSubmit(went)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu("More", systemImage: "ellipsis") {
                Button("Reload", systemImage: "arrow.clockwise") { model?.view.reload() }
                    .disabled(current == nil)
                Button("Open in Safari", systemImage: "safari") {
                    if let current { Browser.outside(current) }
                    close()
                }
                .disabled(current == nil)
                Toggle("Remember sign-ins", systemImage: "person.badge.key", isOn: $keepsSignIns)
            }
        }
        ToolbarItemGroup(placement: .bottomBar) {
            Button("Back", systemImage: "chevron.backward") { model?.view.goBack() }
                .disabled(!(model?.back ?? false))
            Button("Forward", systemImage: "chevron.forward") { model?.view.goForward() }
                .disabled(!(model?.forward ?? false))
            Spacer()
            keep
            if let current { ShareLink(item: current) } else { Button("Share", systemImage: "square.and.arrow.up") {}.disabled(true) }
        }
    }

    @ViewBuilder private var keep: some View {
        switch keeping {
        case .working:
            ProgressView()
        case .kept:
            Label("Kept", systemImage: "checkmark.circle.fill")
        default:
            Button("Keep", systemImage: "tray.and.arrow.down") { kept() }
                .disabled(connection == nil || current == nil)
        }
    }

    private func started() {
        let place = current
        let made = WebModel(keepsSignIns: keepsSignIns)
        model = made
        if let place { made.load(place) } else { typing = true }
        typed = typing ? "" : WebAddress.shown(place)
    }

    private func kept() {
        guard let connection, let page = current else { return }
        keeping = .working
        Task {
            do {
                _ = try await connection.run(Operations.snapshotUrl, .init(url: page.absoluteString))
                keeping = .kept
            } catch {
                keeping = .failed(error.localizedDescription)
            }
        }
    }
}
#endif
