import SwiftUI
import UIKit
import JustCuisineKit

// MARK: - Icône d'ingrédient (affichage réutilisable)
//
// Résout l'icône à afficher pour un ingrédient, dans l'ordre :
//  1. sa photo, si « utiliser la photo comme icône » est coché et qu'elle existe ;
//  2. son icône personnalisée (emoji ou symbole Apple) ;
//  3. à défaut, le symbole dérivé de sa catégorie.

/// Vue compacte affichant l'icône d'un ingrédient à une taille donnée.
struct IngredientIconView: View {
    let ingredient: Ingredient
    var size: CGFloat = 32

    var body: some View {
        Group {
            if ingredient.usePhotoAsIcon,
               let ref = ingredient.photo,
               let img = MediaStore.image(for: ref, maxPixelSize: max(90, size * 3)) {
                Image(uiImage: img)
                    .resizable().scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            } else {
                symbolOrEmoji
                    .frame(width: size, height: size)
                    .background(Theme.accentSoft)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private var symbolOrEmoji: some View {
        switch ingredient.icon {
        case .emoji(let e):
            Text(e).font(.system(size: size * 0.55))
        case .symbol(let name):
            Image(systemName: name)
                .font(.system(size: size * 0.5))
                .foregroundStyle(Theme.accent)
        case .none:
            Image(systemName: ingredient.category.systemImage)
                .font(.system(size: size * 0.5))
                .foregroundStyle(Theme.accent)
        }
    }
}

/// Jeu d'icônes Apple (SF Symbols) proposé pour personnaliser un ingrédient.
/// Volontairement orienté « alimentaire », cohérent avec le reste de l'app.
enum IngredientIconLibrary {
    static let foodSymbols = [
        "carrot", "fish", "leaf.fill", "birthday.cake", "cup.and.saucer.fill", "mug.fill",
        "wineglass.fill", "flame.fill", "fork.knife", "takeoutbag.and.cup.and.straw.fill",
        "cart.fill", "basket.fill", "waterbottle.fill", "popcorn.fill",
        "frying.pan.fill", "oven.fill", "stove.fill", "refrigerator.fill",
        "drop.fill", "snowflake", "scalemass.fill",
    ]
}
