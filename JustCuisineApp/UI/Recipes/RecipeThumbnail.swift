import SwiftUI
import UIKit
import JustCuisineKit

/// Vignette d'une recette : photo si présente, sinon icône personnalisée
/// (emoji ou SF Symbol bleu), sinon icône par défaut.
struct RecipeThumbnail: View {
    let recipe: Recipe
    var variant: RecipeVariant?
    var size: CGFloat = 44

    /// Réglage : utiliser les photos comme icônes (sinon on affiche l'emoji / SF Symbol).
    @AppStorage("usePhotoAsIcon") private var usePhotoAsIcon = true

    private var activeVariant: RecipeVariant { variant ?? recipe.activeVariant }

    var body: some View {
        if usePhotoAsIcon,
           let ref = activeVariant.imageRef,
           let image = MediaStore.image(for: ref, maxPixelSize: max(90, size * 3)) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Theme.accentSoft)
                .frame(width: size, height: size)
                .overlay(glyph)
        }
    }

    @ViewBuilder private var glyph: some View {
        switch recipe.icon {
        case .emoji(let emoji):
            Text(emoji).font(.system(size: size * 0.5))
        case .symbol(let name):
            Image(systemName: name).font(.system(size: size * 0.45)).foregroundStyle(Theme.accent)
        case .none:
            let hasVideo = activeVariant.video != nil || activeVariant.videoURL != nil
            Image(systemName: hasVideo ? "film" : "fork.knife").foregroundStyle(Theme.accent)
        }
    }
}
