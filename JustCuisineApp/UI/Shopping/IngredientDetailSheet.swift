import SwiftUI
import UIKit
import JustCuisineKit

/// Fiche de CONSULTATION d'un ingrédient (lecture seule), affichée en touchant
/// un article depuis la liste de courses : nom, émoji/icône, photo (si
/// renseignée), prix, conditionnement, notes…
///
/// Volontairement séparée de `InventoryEditSheet` : consulter un ingrédient
/// pendant les courses ne doit jamais risquer de le modifier par erreur. La
/// modification reste possible mais exige un geste explicite (bouton
/// « Modifier »), qui ouvre alors `InventoryEditSheet` par-dessus cette fiche.
struct IngredientDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppEnvironment.self) private var env
    let ingredient: Ingredient
    @State private var editing = false
    @State private var viewingPhoto: PhotoViewerItem?
    @State private var adjustingPersonal = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 12) {
                        photo
                        Text(ingredient.name).font(.title3).bold()
                        Text(ingredient.category.displayName)
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                .listRowBackground(Color.clear)

                Section {
                    infoRow(label: String(localized: "Icône"), value: iconDescription)
                    if ingredient.isStaple {
                        infoRow(label: String(localized: "Type"), value: String(localized: "Réserve (ingrédient de base)"))
                    }
                    if ingredient.unitPrice != nil {
                        infoRow(label: String(localized: "Prix indicatif"),
                                value: "≈ \(PriceReference.referenceText(from: ingredient.unitPrice, unit: ingredient.defaultUnit)) € / \(PriceReference.label(for: ingredient.defaultUnit))")
                    }
                    if let pack = ingredient.packaging {
                        infoRow(label: String(localized: "Conditionnement"), value: pack.label ?? String(localized: "\(pack.packSize.display) / paquet"))
                    }
                } header: {
                    Text("Détails")
                }

                inventorySection

                if let notes = ingredient.notes, !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section("Notes") {
                        Text(notes)
                    }
                }
            }
            .navigationTitle("Ingrédient")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Modifier") { editing = true }
                }
            }
            .sheet(isPresented: $editing) {
                InventoryEditSheet(ingredient: ingredient)
            }
            .sheet(item: $viewingPhoto) { item in
                ImageQuickLookView(url: item.url)
            }
            .sheet(isPresented: $adjustingPersonal) {
                PersonalAdjustmentSheet(ingredient: ingredient)
            }
        }
    }

    /// Photo du produit habituellement acheté si renseignée (touchable pour
    /// l'agrandir et zoomer via QuickLook), sinon l'icône (emoji / symbole /
    /// catégorie) en grand format — non touchable dans ce cas, il n'y a rien
    /// à agrandir.
    @ViewBuilder private var photo: some View {
        if let ref = ingredient.photo, let url = MediaStore.url(for: ref), let img = MediaStore.image(for: ref, maxPixelSize: 420) {
            Button {
                viewingPhoto = PhotoViewerItem(url: url)
            } label: {
                ZStack(alignment: .bottomTrailing) {
                    Image(uiImage: img)
                        .resizable().scaledToFill()
                        .frame(width: 140, height: 140)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.caption).bold()
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(.black.opacity(0.45), in: Circle())
                        .padding(6)
                }
            }
            .buttonStyle(.plain)
        } else {
            IngredientIconView(ingredient: ingredient, size: 96)
        }
    }

    /// État de l'inventaire (frigo/placard) pour cet ingrédient — présent que
    /// la fiche soit ouverte depuis les Courses ou depuis l'Inventaire, purement
    /// informatif ici pour la quantité déclarée (la modification se fait via
    /// « Modifier ») ; l'ajustement personnel, lui, est directement actionnable
    /// ci-dessous (geste intentionnel et sans risque, comme la coche des
    /// courses).
    @ViewBuilder private var inventorySection: some View {
        Section {
            if let quantity = env.inventoryQuantity(of: ingredient.id) {
                infoRow(label: String(localized: "En stock"), value: quantity.display)
                if let need = env.weeklyConsumption(for: ingredient.id, in: quantity.unit) {
                    infoRow(label: String(localized: "Cette semaine"), value: String(format: String(localized: "%@ nécessaire"), need.display))
                }
                if let end = env.inventoryProjectedEndOfWeek(for: ingredient.id) {
                    infoRow(label: String(localized: "Estimé fin de semaine"), value: end.display)
                }
            } else {
                infoRow(label: String(localized: "En stock"), value: String(localized: "Non déclaré"))
            }

            // Détail de ce qui compose l'évolution du stock cette semaine :
            // la portion venant des courses (planning + surplus de
            // conditionnement + ajouts manuels non consommés) et la portion
            // personnelle (déclarée par l'utilisateur, peut être négative).
            if let addition = env.weeklyAddition(for: ingredient.id), addition.value != 0 {
                infoRow(label: String(localized: "Courses de la semaine"), value: SignedQuantityText.compact(addition),
                        valueColor: addition.value > 0 ? Theme.ok : Theme.danger)
            }
            if let personal = env.personalAdjustment(for: ingredient.id), personal.value != 0 {
                infoRow(label: String(localized: "Ajustement personnel"), value: SignedQuantityText.compact(personal),
                        valueColor: personal.value > 0 ? Theme.ok : Theme.danger)
            }

            Button {
                adjustingPersonal = true
            } label: {
                Label(env.personalAdjustment(for: ingredient.id) == nil
                      ? "Ajouter un ajustement personnel"
                      : "Gérer l'ajustement personnel",
                      systemImage: "plusminus.circle")
            }
        } header: {
            Text("Inventaire")
        } footer: {
            Text(env.inventoryQuantity(of: ingredient.id) == nil
                 ? "Déclare une quantité depuis l'onglet Inventaire (bouton « Modifier ») pour suivre ce que tu as sous la main. L'ajustement personnel corrige le stock pour un événement ponctuel (ex. « j'ai mangé une baguette de plus »), indépendamment des courses de la semaine."
                 : "L'ajustement personnel corrige le stock pour un événement ponctuel (ex. « j'ai mangé une baguette de plus »), indépendamment des courses de la semaine.")
        }
    }

    private var iconDescription: String {
        switch ingredient.icon {
        case .emoji(let e): return e
        case .symbol: return String(localized: "Icône Apple personnalisée")
        case .none: return String(localized: "Icône de catégorie (par défaut)")
        }
    }

    private func infoRow(label: String, value: String, valueColor: Color? = nil) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(valueColor ?? .primary)
                .fontWeight(valueColor != nil ? .semibold : .regular)
        }
    }
}
