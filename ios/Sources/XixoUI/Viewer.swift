import SwiftUI
import XixoKit
#if canImport(UIKit)
import UIKit
#endif

struct Viewer: View {
    let feed: Feed
    let reference: Reference
    let connection: Connection

    @Environment(\.dismiss) private var dismiss
    @State private var image: Image?
    @State private var sharp = false
    @State private var failure: String?
    @State private var chrome = true

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let image {
                Zoomable(image: image)
                    .ignoresSafeArea()
            } else if let failure {
                ContentUnavailableView {
                    Label("Could not open this", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(failure)
                }
            } else {
                ProgressView().tint(.white)
            }
        }
        .overlay(alignment: .top) {
            if chrome {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                            .frame(width: 36, height: 36)
                            .background(.black.opacity(0.45), in: Circle())
                    }
                    .accessibilityLabel("Close")

                    Spacer()

                    if !sharp, image != nil {
                        ProgressView().tint(.white)
                            .padding(.trailing, 8)
                    }

                    ShareLink(item: connection.origin.appending(path: "items/\(feed.id)")) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.body.weight(.semibold))
                            .frame(width: 36, height: 36)
                            .background(.black.opacity(0.45), in: Circle())
                    }
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .transition(.opacity)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.easeInOut(duration: 0.2)) { chrome.toggle() } }
        .preferredColorScheme(.dark)
        .barsHidden(!chrome)
        .task { await load() }
    }

    private func load() async {
        if let path = reference.thumbnailUrl ?? feed.thumbnailUrl, let small = await Remote.image(path, connection) {
            image = small
        }

        do {
            let data = try await Images.shared.data(at: reference.hiresUrl ?? reference.contentUrl, from: connection)
            guard let full = Image(data: data) else { throw XixoError.decoding("\(reference.filename) is not an image this phone can show.") }
            image = full
            sharp = true
        } catch {
            if image == nil { failure = error.localizedDescription }
        }
    }
}

extension Reference {
    var isImage: Bool {
        contentType.hasPrefix("image/")
    }
}

extension View {
    func barsHidden(_ hidden: Bool) -> some View {
        #if os(iOS)
        statusBarHidden(hidden)
        #else
        self
        #endif
    }

    func viewer(_ viewing: Binding<Reference?>, feed: Feed?, connection: Connection) -> some View {
        #if os(iOS)
        fullScreenCover(item: viewing) { reference in
            if let feed { Viewer(feed: feed, reference: reference, connection: connection) }
        }
        #else
        sheet(item: viewing) { reference in
            if let feed { Viewer(feed: feed, reference: reference, connection: connection) }
        }
        #endif
    }
}

#if os(iOS)
struct Zoomable: UIViewRepresentable {
    let image: Image

    func makeUIView(context: Context) -> UIScrollView {
        let scroll = UIScrollView()
        scroll.delegate = context.coordinator
        scroll.minimumZoomScale = 1
        scroll.maximumZoomScale = 6
        scroll.showsVerticalScrollIndicator = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.backgroundColor = .black

        let hosted = UIHostingController(rootView: AnyView(image.resizable().scaledToFit()))
        hosted.view.backgroundColor = .clear
        hosted.view.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(hosted.view)
        NSLayoutConstraint.activate([
            hosted.view.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            hosted.view.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            hosted.view.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            hosted.view.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            hosted.view.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            hosted.view.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
        ])
        context.coordinator.hosted = hosted

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        scroll.addGestureRecognizer(doubleTap)

        return scroll
    }

    func updateUIView(_ scroll: UIScrollView, context: Context) {
        context.coordinator.hosted?.rootView = AnyView(image.resizable().scaledToFit())
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        var hosted: UIHostingController<AnyView>?

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            hosted?.view
        }

        @objc func doubleTapped(_ gesture: UITapGestureRecognizer) {
            guard let scroll = gesture.view as? UIScrollView else { return }
            if scroll.zoomScale > 1 {
                scroll.setZoomScale(1, animated: true)
            } else {
                let point = gesture.location(in: hosted?.view)
                let size = CGSize(width: scroll.bounds.width / 3, height: scroll.bounds.height / 3)
                scroll.zoom(to: CGRect(origin: CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2), size: size), animated: true)
            }
        }
    }
}
#else
struct Zoomable: View {
    let image: Image

    var body: some View {
        image.resizable().scaledToFit()
    }
}
#endif
