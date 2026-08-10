import SwiftUI
import QuickLook

/// Aperçu plein écran d'une image avec zoom (pincer/double-tap), partage et
/// enregistrement — délègue entièrement à QuickLook (`QLPreviewController`),
/// le composant système d'Apple prévu pour ça, plutôt que de réinventer un
/// visualiseur maison.
struct ImageQuickLookView: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator(url: url) }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {
        context.coordinator.url = url
        uiViewController.reloadData()
    }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        var url: URL
        init(url: URL) { self.url = url }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}

/// Élément identifiable pour piloter la présentation en `.sheet(item:)` (une
/// simple `URL` n'est pas `Identifiable`).
struct PhotoViewerItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
}
