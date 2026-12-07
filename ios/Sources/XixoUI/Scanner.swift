#if os(iOS)
import PDFKit
import SwiftUI
import VisionKit

struct Scanner: UIViewControllerRepresentable {
    let done: ([UIImage]) -> Void

    static var isSupported: Bool {
        VNDocumentCameraViewController.isSupported
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(done: done)
    }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, @preconcurrency VNDocumentCameraViewControllerDelegate {
        let done: ([UIImage]) -> Void

        init(done: @escaping ([UIImage]) -> Void) {
            self.done = done
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            done((0..<scan.pageCount).map { scan.imageOfPage(at: $0) })
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            done([])
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            done([])
        }
    }
}

enum ScannedPDF {
    static func data(_ pages: [UIImage]) -> Data? {
        let document = PDFDocument()

        for (index, image) in pages.enumerated() {
            if let page = PDFPage(image: image) { document.insert(page, at: index) }
        }

        return document.pageCount == 0 ? nil : document.dataRepresentation()
    }

    static func filename(at date: Date = .now) -> String {
        let stamp = date.formatted(.iso8601.year().month().day().dateSeparator(.dash).time(includingFractionalSeconds: false).timeSeparator(.omitted))
        return "Scan \(stamp.replacingOccurrences(of: "T", with: " ")).pdf"
    }
}
#endif
