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
    var blocked: [String] = []

    private var watching: [NSKeyValueObservation] = []
    private let listener = BlockedListener()

    init(keepsSignIns: Bool) {
        let settings = WKWebViewConfiguration()
        settings.websiteDataStore = keepsSignIns ? .default() : .nonPersistent()
        settings.allowsInlineMediaPlayback = true
        settings.upgradeKnownHostsToHTTPS = true
        view = WKWebView(frame: .zero, configuration: settings)
        view.allowsBackForwardNavigationGestures = true
        super.init()
        view.navigationDelegate = self
        view.uiDelegate = self
        listener.heard = { [weak self] hosts in
            guard let self else { return }
            blocked = Trackers.counted(blocked + hosts, on: view.url?.host())
        }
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
        view.load(URLRequest(url: WebAddress.cleaned(url)))
    }

    func captured() async throws -> (archive: Data, picture: Data) {
        let archive: Data = try await withCheckedThrowingContinuation { answer in
            view.createWebArchiveData { answer.resume(with: $0) }
        }

        return (archive, try await view.pdf())
    }

    func block() async {
        let store = WKContentRuleListStore.default()
        var rules = try? await store?.contentRuleList(forIdentifier: Trackers.identifier)
        if rules == nil {
            rules = try? await store?.compileContentRuleList(forIdentifier: Trackers.identifier, encodedContentRuleList: Trackers.rules)
        }
        guard let rules else { return }

        let held = view.configuration.userContentController
        held.add(rules)
        held.addUserScript(WKUserScript(source: Trackers.finder, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        held.add(listener, name: "blocked")
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        blocked = []
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = action.request.url, let scheme = url.scheme?.lowercased() else { return .cancel }
        if ["http", "https"].contains(scheme), action.targetFrame?.isMainFrame == true,
           (action.request.httpMethod ?? "GET") == "GET", case let clean = WebAddress.cleaned(url), clean != url {
            webView.load(URLRequest(url: clean))
            return .cancel
        }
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

@MainActor
final class BlockedListener: NSObject, WKScriptMessageHandler {
    var heard: (([String]) -> Void)?

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let hosts = message.body as? [String] else { return }
        heard?(Array(hosts.prefix(500)))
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
    @AppStorage("web.blocksTrackers") private var blocksTrackers = true
    @State private var typed = ""
    @State private var erased = false
    @State private var showingShield = false
    @State private var notice: String?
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
                                                       description: Text(welcome))
                                    .background(.background)
                            }
                        }
                        .overlay(alignment: .bottom) {
                            if let notice {
                                Text(notice)
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(.regularMaterial, in: Capsule())
                                    .padding(.bottom, 24)
                                    .transition(.opacity)
                            }
                        }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
        }
        .onChange(of: model?.url) { if !typing { typed = WebAddress.shown(current) } }
        .onChange(of: typing) { typed = typing ? current?.absoluteString ?? "" : WebAddress.shown(current) }
        .task(id: [keepsSignIns, blocksTrackers]) {
            if !keepsSignIns {
                await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
            }
            await started()
        }
        .sheet(isPresented: $showingShield) { shield }
        .alert("The page was not kept", isPresented: Binding(get: { if case .failed = keeping { true } else { false } },
                                                            set: { if !$0 { keeping = .ready } })) {
            Button("OK", role: .cancel) {}
        } message: {
            if case .failed(let why) = keeping { Text(why) }
        }
    }

    private var current: URL? { model?.url ?? (erased ? nil : start) }

    private var welcome: String {
        let kept = keepsSignIns ? "Sign-ins are remembered." : "Nothing is remembered after you close."
        let guarded = blocksTrackers ? "Trackers are blocked. " : ""

        return "Type an address or a search above. \(guarded)\(kept)"
    }

    private var shield: some View {
        NavigationStack {
            List {
                Section {
                    Toggle("Block trackers", isOn: $blocksTrackers)
                    Toggle("Remember sign-ins", isOn: $keepsSignIns)
                } footer: {
                    Text("Trackers are blocked, tracking codes are cut from links, and pages use HTTPS when they can. Every site forgets you when you close the browser, unless you turn on Remember sign-ins.")
                }
                if blocksTrackers, let model, !model.blocked.isEmpty {
                    Section("Blocked on this page") {
                        ForEach(model.blocked, id: \.self) { Text($0) }
                    }
                }
            }
            .navigationTitle("Privacy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { showingShield = false } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func erase() {
        Task {
            if !keepsSignIns {
                await WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
            }
            erased = true
            model = nil
            keeping = .ready
            await started()
            withAnimation { notice = keepsSignIns ? "Pages erased" : "Browsing erased" }
            try? await Task.sleep(for: .seconds(2))
            withAnimation { notice = nil }
        }
    }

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
                if let current { ShareLink("Share", item: current) }
            }
        }
        ToolbarItemGroup(placement: .bottomBar) {
            Button("Back", systemImage: "chevron.backward") { model?.view.goBack() }
                .disabled(!(model?.back ?? false))
            Button("Forward", systemImage: "chevron.forward") { model?.view.goForward() }
                .disabled(!(model?.forward ?? false))
            Spacer()
            Button { showingShield = true } label: {
                HStack(spacing: 3) {
                    Image(systemName: blocksTrackers ? "shield.lefthalf.filled" : "shield.slash")
                    if !guarded.isEmpty { Text(guarded).font(.footnote.weight(.semibold)).monospacedDigit() }
                }
            }
            .accessibilityLabel(guarded.isEmpty ? "Privacy" : "Privacy, \(guarded) trackers blocked")
            Button("Erase", systemImage: "trash", action: erase)
                .disabled(current == nil)
            keep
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

    private var guarded: String {
        let count = model?.blocked.count ?? 0

        return blocksTrackers && count > 0 ? "\(count)" : ""
    }

    private func started() async {
        let place = current
        let made = WebModel(keepsSignIns: keepsSignIns)
        if blocksTrackers { await made.block() }
        model = made
        typed = WebAddress.shown(place)
        if let place {
            made.load(place)
        } else {
            try? await Task.sleep(for: .milliseconds(450))
            typing = true
        }
    }

    private func kept() {
        guard let connection, let page = current else { return }
        keeping = .working
        Task {
            do {
                guard let model, !model.loading else {
                    keeping = .failed("The page is still loading. Wait for it to finish, then choose Keep.")
                    return
                }
                let made = try await model.captured()
                let stem = Capture.stem(title: model.title, host: page.host())
                let into = Destination.current(for: connection.origin)?.id
                _ = try await connection.upload(made.picture, named: "\(stem).pdf", type: Capture.pictureType,
                                                at: Phone.path(.pages, "\(stem).pdf"), into: into)
                _ = try await connection.upload(made.archive, named: "\(stem).webarchive", type: Capture.archiveType,
                                                at: Phone.path(.pages, "\(stem).webarchive"), into: into)
                keeping = .kept
            } catch {
                keeping = .failed(error.localizedDescription)
            }
        }
    }
}
#endif
