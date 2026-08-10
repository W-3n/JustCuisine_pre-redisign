import SwiftUI
import UniformTypeIdentifiers
import JustCuisineKit

/// Import / Export via l'app Fichiers (100 % local).
/// - Collections de recettes : import FUSION (additif, jamais d'écrasement).
/// - Sauvegarde complète : export / restauration (remplace tout, pour changer d'appareil).
struct DataSettingsView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var isExporting = false
    @State private var exportDocument = BackupDocument(data: Data())
    @State private var pendingBundle: ExportBundle?
    @State private var confirmReplace = false
    @State private var message: String?

    /// Distingue les deux flux d'import (sauvegarde complète vs collection de
    /// recettes) via un SEUL `.fileImporter`. Deux `.fileImporter` séparés
    /// chaînés sur la même vue ne fonctionnent pas de façon fiable en SwiftUI :
    /// seul le dernier déclaré se déclenche réellement, l'autre reste muet au
    /// tap — c'était le bug du bouton « Restaurer une sauvegarde… » inactif.
    ///
    /// IMPORTANT : la présentation (`isImporting`) et le type d'import
    /// (`pendingImportKind`) sont deux états SÉPARÉS. Avec un seul état, SwiftUI
    /// remet la liaison de présentation à `false` — donc le type à `nil` — AVANT
    /// d'appeler le callback : celui-ci ne savait plus quoi faire du fichier
    /// choisi et sortait sans rien importer. C'était le bug « Importer une
    /// collection de recettes ne fait rien ».
    private enum ImportKind { case backup, collection }
    @State private var pendingImportKind: ImportKind?
    @State private var isImporting = false

    var body: some View {
        List {
            Section {
                Button {
                    pendingImportKind = .collection
                    isImporting = true
                } label: {
                    Label("Importer une collection de recettes", systemImage: "tray.and.arrow.down")
                }
            } header: {
                Text("Partager des recettes")
            } footer: {
                Text("Ajoute les recettes reçues d'un autre utilisateur à votre base, sans rien écraser. Pour partager les vôtres : onglet Recettes → bouton Partager (en haut à gauche). Filtrez par tag pour ne partager qu'un « dossier ».")
            }

            Section {
                Button {
                    exportDocument = BackupDocument.from(env.makeExportBundle())
                    isExporting = true
                } label: {
                    Label("Exporter tout (.json)", systemImage: "square.and.arrow.up")
                }
                Button(role: .destructive) {
                    pendingImportKind = .backup
                    isImporting = true
                } label: {
                    Label("Restaurer une sauvegarde…", systemImage: "arrow.counterclockwise")
                }
            } header: {
                Text("Sauvegarde complète (changer d'appareil)")
            } footer: {
                Text("La restauration REMPLACE toutes vos données par le fichier choisi (confirmation demandée). 100 % local.")
            }

            Section {
                NavigationLink {
                    AdvancedDataView()
                } label: {
                    Label("Avancé (JSON & prompts)", systemImage: "curlybraces")
                }
            } footer: {
                Text("Structure JSON d'une recette et générateur de prompt pour créer des recettes avec un LLM.")
            }
        }
        .navigationTitle("Import / Export")
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(isPresented: $isExporting, document: exportDocument, contentType: .json,
                      defaultFilename: "JustCuisine-\(Self.stamp())") { result in
            if case .failure(let error) = result { message = error.localizedDescription }
        }
        .fileImporter(
            isPresented: $isImporting,
            allowedContentTypes: [RecipeFileType.utType, .json]
        ) { result in
            let kind = pendingImportKind
            pendingImportKind = nil
            switch kind {
            case .backup: handleBackupImport(result)
            case .collection: handleCollectionImport(result)
            case nil: break
            }
        }
        .confirmationDialog("Remplacer toutes les données par le fichier importé ?",
                            isPresented: $confirmReplace, titleVisibility: .visible) {
            Button("Remplacer tout", role: .destructive) {
                if let bundle = pendingBundle { env.importBundle(bundle) }
                pendingBundle = nil
            }
            Button("Annuler", role: .cancel) { pendingBundle = nil }
        }
        .alert("Import / Export", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(message ?? "") }
    }

    private func handleBackupImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            guard let data = Self.readSecurityScoped(url) else {
                message = String(localized: "Fichier illisible : impossible d'y accéder.")
                return
            }
            guard let bundle = AppJSON.decode(ExportBundle.self, from: data) else {
                // Confusion fréquente : on a choisi une COLLECTION là où une
                // sauvegarde complète est attendue. On le dit, et on indique le
                // bon bouton plutôt que de renvoyer une erreur opaque.
                message = AppJSON.decode(RecipeCollection.self, from: data) != nil
                    ? String(localized: "Ce fichier est une collection de recettes, pas une sauvegarde complète. Utilisez « Importer une collection de recettes » ci-dessus : vos données actuelles seront conservées.")
                    : String(localized: "Fichier de sauvegarde illisible ou incompatible.")
                return
            }
            pendingBundle = bundle
            confirmReplace = true
        case .failure(let error):
            message = error.localizedDescription
        }
    }

    private func handleCollectionImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            guard let data = Self.readSecurityScoped(url) else {
                message = String(localized: "Fichier illisible : impossible d'y accéder.")
                return
            }
            guard let collection = AppJSON.decode(RecipeCollection.self, from: data) else {
                // Symétrique du cas ci-dessus : une sauvegarde complète choisie
                // ici est reconnue et orientée vers le bon bouton.
                message = AppJSON.decode(ExportBundle.self, from: data) != nil
                    ? String(localized: "Ce fichier est une sauvegarde complète, pas une collection de recettes. Utilisez « Restaurer une sauvegarde… » — attention, cette action remplace toutes vos données.")
                    : String(localized: "Collection illisible ou format incompatible.")
                return
            }
            // Route commune : 1 recette → import auto ; plusieurs → écran de sélection.
            // Le bilan (et les doublons) est présenté par la racine de l'app.
            // `afterDismissingModal` : le sélecteur de fichiers vient de se fermer,
            // on laisse iOS terminer son animation avant de présenter l'écran de
            // sélection — sinon celui-ci est purement et simplement ignoré.
            env.receiveCollection(collection, afterDismissingModal: true)
        case .failure(let error):
            message = error.localizedDescription
        }
    }

    /// Lecture d'un fichier choisi hors du bac à sable de l'app. L'accès
    /// « security-scoped » DOIT être ouvert avant lecture et refermé après,
    /// sinon la lecture échoue silencieusement (fichier sur iCloud Drive, une
    /// autre app…).
    private static func readSecurityScoped(_ url: URL) -> Data? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try? Data(contentsOf: url)
    }

    private static func stamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}
