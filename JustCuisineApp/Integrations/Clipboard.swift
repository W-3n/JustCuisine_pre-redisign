import UIKit

/// Presse-papier (port système « Pasteboard » du CdC — bouton « Copier le prompt »).
enum Clipboard {
    static func copy(_ text: String) {
        UIPasteboard.general.string = text
    }
}
