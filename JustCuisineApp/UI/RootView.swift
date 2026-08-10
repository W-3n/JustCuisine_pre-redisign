import SwiftUI

/// Racine : navigation par onglets + onboarding + pop-up de nouveautés.
struct RootView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("hasOnboarded") private var hasOnboarded = false
    @AppStorage("lastSeenVersion") private var lastSeenVersion = ""

    private let currentVersion = "1.6"

    var body: some View {
        TabView {
            PlanningView()
                .tabItem { Label("Semaine", systemImage: "calendar") }
            InventoryView()
                .tabItem { Label("Inventaire", systemImage: "book") }
            ShoppingListView()
                .tabItem { Label("Courses", systemImage: "cart") }
            LeftoversView()
                .tabItem { Label("Restes", systemImage: "arrow.3.trianglepath") }
            SettingsView()
                .tabItem { Label("Réglages", systemImage: "gearshape") }
        }
        .task {
            env.processPendingImports()
            env.processPendingCommands()
            // Préchauffage de la feuille de partage native une fois l'app posée
            // (le premier « Partager » coûtait sinon plusieurs centaines de ms
            // sur le thread principal, ressenti comme un gel de l'app).
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            RecipeShareFiles.warmUpShareSheet()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { env.processPendingImports(); env.processPendingCommands() }
        }
        // Réception d'un fichier .justcuisine (AirDrop, Messages, Mail, Fichiers).
        .onOpenURL { url in env.handleIncomingFile(url) }
        // Fichier reçu illisible : on le dit, au lieu de ne rien faire du tout.
        .alert("Fichier non reconnu", isPresented: Binding(
            get: { env.incomingFileError != nil },
            set: { if !$0 { env.incomingFileError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(env.incomingFileError ?? "")
        }
        // Import multiple : écran de sélection.
        .sheet(isPresented: Binding(
            get: { env.incomingCollection != nil },
            set: { if !$0 { env.incomingCollection = nil } })) {
            if let collection = env.incomingCollection {
                ImportSelectionView(collection: collection)
            }
        }
        // Bilan d'import (recette unique auto-importée, ou fin de sélection).
        .alert("Import de recettes", isPresented: Binding(
            get: { env.lastImportSummary != nil },
            set: { if !$0 { env.lastImportSummary = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importMessage(env.lastImportSummary))
        }
        // Nouvelle semaine détectée : les restes de la semaine écoulée ont été
        // reportés automatiquement dans l'inventaire (voir AppEnvironment.rollPantryIfNewWeek).
        .alert("Semaine terminée", isPresented: Binding(
            get: { env.pantryRollNotice != nil },
            set: { if !$0 { env.pantryRollNotice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(env.pantryRollNotice ?? "")
        }
        .fullScreenCover(isPresented: Binding(
            get: { !hasOnboarded },
            set: { if !$0 { hasOnboarded = true } })) {
            OnboardingView { hasOnboarded = true }
        }
        .sheet(isPresented: Binding(
            get: { hasOnboarded && lastSeenVersion != currentVersion },
            set: { if !$0 { lastSeenVersion = currentVersion } })) {
            WhatsNewView(version: currentVersion) { lastSeenVersion = currentVersion }
        }
    }

    private func importMessage(_ summary: AppEnvironment.ImportSummary?) -> String {
        guard let summary else { return "" }
        if summary.imported == 0 { return String(localized: "Aucune recette importée.") }
        var msg = summary.imported == 1 ? String(localized: "1 recette importée.") : String(format: String(localized: "%ld recettes importées."), summary.imported)
        msg += " " + String(localized: "Retrouvez-les sous « Ajout récent ».")
        if summary.hasDuplicates {
            let names = summary.duplicateNames.joined(separator: ", ")
            msg += "\n\n" + String(format: String(localized: "Doublon(s) détecté(s) : %@. Importée(s) avec « (importé) » à la fin du nom — aucune de vos recettes n'a été écrasée. Vous pouvez les renommer ou les supprimer."), names)
        }
        return msg
    }
}
