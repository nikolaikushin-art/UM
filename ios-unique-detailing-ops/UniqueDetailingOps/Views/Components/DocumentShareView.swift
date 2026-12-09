import SwiftUI
import UIKit

/// A generated document waiting to be shared, printed or saved.
nonisolated struct ShareableDocument: Identifiable, Sendable, Hashable {
    let id: UUID
    let url: URL

    nonisolated init(url: URL) {
        self.id = UUID()
        self.url = url
    }
}

/// The system share sheet. Printing comes free with it: for a PDF iOS offers
/// AirPrint, "Save to Files" and "Mail" without the app touching any of them,
/// which is exactly how a document should leave a privacy-sensitive app — the
/// person decides the destination, not the code.
struct DocumentShareView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.excludedActivityTypes = [.assignToContact, .addToReadingList]
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

extension View {
    /// Presents the share sheet for a generated document.
    func documentShare(_ document: Binding<ShareableDocument?>) -> some View {
        sheet(item: document) { item in
            DocumentShareView(url: item.url)
                .ignoresSafeArea()
        }
    }
}
