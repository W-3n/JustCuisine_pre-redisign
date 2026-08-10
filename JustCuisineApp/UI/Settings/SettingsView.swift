import SwiftUI
import JustCuisineKit

/// Écran « Réglages » : hub de configuration.
struct SettingsView: View {
    @Environment(AppEnvironment.self) private var env
    @AppStorage("usePhotoAsIcon") private var usePhotoAsIcon = true

    var body: some View {
        NavigationStack {
            List {
                Section("Planification") {
                    NavigationLink { CalendarSettingsView() } label: {
                        Label("Calendrier & créneaux", systemImage: "calendar")
                    }
                    NavigationLink { BreakfastSettingsView() } label: {
                        Label("Petit-déjeuner", systemImage: "sunrise")
                    }
                    NavigationLink { MenuFilterSettingsView() } label: {
                        Label("Filtre du menu", systemImage: "line.3.horizontal.decrease.circle")
                    }
                    NavigationLink { EquipmentSettingsView() } label: {
                        Label("Équipement", systemImage: "stove")
                    }
                    NavigationLink { BudgetSettingsView() } label: {
                        Label("Budget & courses", systemImage: "eurosign.circle")
                    }
                }

                Section("Données") {
                    NavigationLink { DataSettingsView() } label: {
                        Label("Import / Export & partage", systemImage: "arrow.up.arrow.down.circle")
                    }
                    NavigationLink { ShortcutsInfoView() } label: {
                        Label("Raccourcis & Siri", systemImage: "app.connected.to.app.below.fill")
                    }
                }

                Section {
                    Toggle("Utiliser les photos comme icônes", isOn: $usePhotoAsIcon)
                } header: {
                    Text("Affichage")
                } footer: {
                    Text("Si désactivé, les recettes affichent leur emoji ou icône Apple même quand elles ont une photo.")
                }

                Section("Application") {
                    NavigationLink { TutorialsView() } label: {
                        Label("Tutoriels & aide", systemImage: "questionmark.circle")
                    }
                    NavigationLink { FeedbackView() } label: {
                        Label("Envoyer un retour", systemImage: "envelope")
                    }
                    NavigationLink { SupportView() } label: {
                        Label("Soutenir le projet", systemImage: "heart")
                    }
                    NavigationLink { AboutView() } label: {
                        Label("À propos & confidentialité", systemImage: "info.circle")
                    }
                }
            }
            .navigationTitle("Réglages")
        }
    }
}

/// Raccourcis exposés — refonte + lien vers le guide détaillé.
struct ShortcutsInfoView: View {
    private struct ActionInfo: Identifiable {
        let id = UUID()
        let title: String
        let subtitle: String
        let icon: String
    }

    private let actions: [ActionInfo] = [
        .init(title: String(localized: "Envoyer la liste de courses"), subtitle: String(localized: "Vers l'app Rappels"), icon: "cart"),
        .init(title: String(localized: "Repas du jour"), subtitle: String(localized: "Siri / widget"), icon: "fork.knife"),
        .init(title: String(localized: "Consulter mes restes"), subtitle: String(localized: "Siri / widget"), icon: "arrow.3.trianglepath"),
        .init(title: String(localized: "Copier le prompt des restes"), subtitle: String(localized: "Presse-papiers"), icon: "doc.on.clipboard"),
        .init(title: String(localized: "Ajouter une recette depuis un lien"), subtitle: String(localized: "Partage / Raccourcis"), icon: "link.badge.plus"),
        .init(title: String(localized: "Importer une recette (JSON)"), subtitle: String(localized: "Raccourcis"), icon: "square.and.arrow.down"),
    ]

    var body: some View {
        List {
            Section {
                ForEach(actions) { action in
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Theme.accentSoft).frame(width: 34, height: 34)
                            Image(systemName: action.icon).foregroundStyle(Theme.accent)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(action.title).font(.subheadline).bold()
                            Text(action.subtitle).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("Actions disponibles")
            } footer: {
                Text("Ajoutez-les depuis l'app Raccourcis (recherchez « JustCuisine ») pour Siri, un widget ou la feuille de partage.")
            }

            Section {
                NavigationLink {
                    TutorialArticleView(article: Tutorials.raccourcis)
                } label: {
                    Label("Ouvrir le guide détaillé", systemImage: "book")
                }
            } footer: {
                Text("Exemples pas à pas, feuille de partage et format JSON attendu.")
            }
        }
        .navigationTitle("Raccourcis & Siri")
    }
}

/// Soutien (don discret, jamais imposé — CdC).
struct SupportView: View {
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "cup.and.saucer.fill").font(.largeTitle).foregroundStyle(Theme.accent)
            Text("JustCuisine est gratuit").font(.title3).bold()
            Text("Sans pub, sans compte, sans collecte. Un don discret aide au développement — jamais imposé.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Spacer()
        }
        .padding(28)
        .navigationTitle("Soutenir")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// À propos + confidentialité + nouveautés.
struct AboutView: View {
    static let appVersion = "1.5"

    static let whatsNew = [
        String(localized: "Filtres avancés des recettes (tags combinés, note, temps, origine, conservation), aussi disponibles au remplacement d'un repas."),
        String(localized: "Filtre du menu de la semaine (Réglages) : mêmes critères, appliqués aux recettes candidates de la génération automatique."),
        String(localized: "Partage natif des recettes (AirDrop, Messages, Mail) en JustCuisine ou en PDF."),
        String(localized: "Réception guidée : import auto d'une recette, écran de sélection pour plusieurs."),
        String(localized: "Doublons jamais écrasés : import avec « (importé) » et information claire."),
        String(localized: "Sélection multiple native : cercles, glissement à deux doigts, actions groupées."),
        String(localized: "Tags système « Ajout récent » et « Non noté » (disparaît dès la notation)."),
        String(localized: "Page avancée : structure JSON copiable et générateur de prompt LLM."),
    ]

    var body: some View {
        List {
            Section {
                LabeledContent("Version", value: Self.appVersion)
                LabeledContent("Confidentialité", value: "100 % local")
            }

            Section("Confidentialité & vie privée") {
                privacyRow("lock.shield", String(localized: "Aucune donnée ne quitte l'appareil"), String(localized: "Pas de serveur, aucun réseau requis."))
                privacyRow("person.crop.circle.badge.xmark", String(localized: "Pas de compte"), String(localized: "Aucune inscription, aucune identité."))
                privacyRow("hand.raised.slash", String(localized: "Pas de pub, pas de traqueurs"), String(localized: "Aucune collecte ni analyse comportementale."))
                privacyRow("photo.on.rectangle.angled", String(localized: "Accès photo privé"), String(localized: "Le sélecteur d'Apple ne donne accès qu'aux photos que vous choisissez — aucune autorisation sur la photothèque."))
                privacyRow("bell.badge", String(localized: "Rappels sur demande"), String(localized: "L'app n'écrit dans Rappels que lorsque vous exportez votre liste."))
                privacyRow("brain", String(localized: "Aucun LLM embarqué"), String(localized: "Le prompt « idée recette » se copie pour un outil externe ; rien n'est envoyé automatiquement."))
                privacyRow("externaldrive", String(localized: "Vous gardez le contrôle"), String(localized: "Export / import manuels via Fichiers ; les médias restent sur l'appareil."))
            }

            Section("Nouveautés de cette version") {
                ForEach(Self.whatsNew, id: \.self) { item in
                    Label(item, systemImage: "sparkle").labelStyle(.titleAndIcon).font(.callout)
                }
            }

            Section {
                NavigationLink { FeedbackView() } label: {
                    Label("Envoyer un retour", systemImage: "envelope")
                }
            } footer: {
                Text("Vos retours sont bienvenus — jamais de sollicitation intrusive.")
            }
        }
        .navigationTitle("À propos")
    }

    private func privacyRow(_ icon: String, _ title: String, _ subtitle: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).foregroundStyle(Theme.accent).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline).bold()
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
