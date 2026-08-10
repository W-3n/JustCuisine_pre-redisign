import SwiftUI
import UIKit
import UniformTypeIdentifiers
import JustCuisineKit

// MARK: - Partage natif des recettes (Share Sheet iOS)
//
// Deux formats :
//  • JustCuisine (.justcuisine, JSON) : importable par un autre utilisateur.
//  • PDF : fiche lisible/imprimable pour qui n'a pas l'app.
// Le partage passe par UIActivityViewController (AirDrop, Messages, Mail…).

/// Identifiant et extension du type de document JustCuisine (déclaré dans Info.plist).
enum RecipeFileType {
    static let identifier = "com.justcuisine.recipes"
    static let fileExtension = "justcuisine"
    /// Type déclaré dans Info.plist (conforme à JSON). Si le lookup échoue (la
    /// fusion d'Info.plist n'a pas été prise en compte par Xcode), on retombe sur
    /// un type DÉRIVÉ de l'extension, puis sur `.json` : jamais
    /// `UTType(exportedAs:)`, qui plante à l'exécution quand l'identifiant n'est
    /// pas réellement déclaré — un sélecteur de fichiers ne doit jamais faire
    /// tomber l'app.
    static var utType: UTType {
        UTType(identifier)
            ?? UTType(filenameExtension: fileExtension, conformingTo: .json)
            ?? .json
    }
}

/// Élément partageable (Identifiable pour `.sheet(item:)`).
struct ShareItem: Identifiable {
    let id = UUID()
    let urls: [URL]
}

/// Enveloppe SwiftUI d'UIActivityViewController (Share Sheet natif).
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Écriture des fichiers temporaires à partager.
enum RecipeShareFiles {
    private static var directory: URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("JustCuisineShare", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Nettoie un nom de fichier (retire séparateurs et caractères gênants).
    static func safeName(_ raw: String) -> String {
        let cleaned = raw.replacingOccurrences(of: "/", with: "-")
            .components(separatedBy: CharacterSet(charactersIn: ":\\?%*|\"<>")).joined()
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "JustCuisine" : cleaned
    }

    /// Écrit une collection `.justcuisine` (JSON) et renvoie son URL temporaire.
    ///
    /// ASYNCHRONE et hors du thread principal : encoder puis écrire une
    /// collection de plusieurs dizaines de recettes (avec toutes leurs étapes et
    /// explications) prend un temps sensible. Fait sur le thread principal,
    /// l'interface se figeait pendant toute l'opération — l'app paraissait
    /// plantée au premier partage.
    static func writeCollection(_ collection: RecipeCollection, filename: String) async -> URL? {
        let destination = directory.appendingPathComponent("\(safeName(filename)).\(RecipeFileType.fileExtension)")
        return await Task.detached(priority: .userInitiated) {
            guard let data = try? AppJSON.prettyEncoder.encode(collection) else { return nil }
            do { try data.write(to: destination, options: .atomic); return destination } catch { return nil }
        }.value
    }

    /// Écrit des données PDF et renvoie l'URL temporaire (hors thread principal,
    /// même raison que ci-dessus : un PDF multi-recettes pèse plusieurs Mo).
    static func writePDF(_ data: Data, filename: String) async -> URL? {
        let destination = directory.appendingPathComponent("\(safeName(filename)).pdf")
        return await Task.detached(priority: .userInitiated) {
            do { try data.write(to: destination, options: .atomic); return destination } catch { return nil }
        }.value
    }

    /// Prépare la feuille de partage native EN AMONT (première utilisation
    /// uniquement). `UIActivityViewController` charge ses extensions — AirDrop en
    /// tête — à sa toute première instanciation, ce qui coûte plusieurs centaines
    /// de millisecondes sur le thread principal et donnait l'impression que
    /// « Partager » gelait l'app. On paye ce coût une fois, au démarrage, pendant
    /// que l'utilisateur regarde son planning.
    @MainActor static func warmUpShareSheet() {
        guard !hasWarmedUp else { return }
        hasWarmedUp = true
        _ = UIActivityViewController(activityItems: ["JustCuisine"], applicationActivities: nil).view
    }

    @MainActor private static var hasWarmedUp = false
}
