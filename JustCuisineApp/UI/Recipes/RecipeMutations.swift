import Foundation
import JustCuisineKit

// Helpers d'édition « copy-with » (les entités du moteur sont immuables).

extension Recipe {
    func with(
        name: String? = nil,
        isFavorite: Bool? = nil,
        isArchived: Bool? = nil,
        variants: [RecipeVariant]? = nil,
        defaultVariantID: UUID? = nil,
        tags: Set<String>? = nil,
        icon: RecipeIcon?? = nil,
        isBuiltIn: Bool? = nil,
        addedAt: Date?? = nil
    ) -> Recipe {
        Recipe(
            id: id,
            name: name ?? self.name,
            variants: variants ?? self.variants,
            defaultVariantID: defaultVariantID ?? self.defaultVariantID,
            isFavorite: isFavorite ?? self.isFavorite,
            isArchived: isArchived ?? self.isArchived,
            tags: tags ?? self.tags,
            icon: icon ?? self.icon,
            isBuiltIn: isBuiltIn ?? self.isBuiltIn,
            addedAt: addedAt ?? self.addedAt)
    }
}

extension RecipeVariant {
    func with(
        label: String? = nil,
        ingredients: [RecipeIngredient]? = nil,
        servingsBase: Int? = nil,
        activePrepTime: TimeSpan? = nil,
        activePrepTimeOverride: TimeSpan?? = nil,
        totalTime: TimeSpan? = nil,
        shelfLifeDays: Int?? = nil,
        rating: Int?? = nil,
        constraints: RecipeConstraints? = nil,
        steps: [RecipeStep]? = nil,
        video: MediaRef?? = nil,
        videoURL: URL?? = nil,
        imageRef: MediaRef?? = nil,
        notes: String?? = nil
    ) -> RecipeVariant {
        RecipeVariant(
            id: id,
            label: label ?? self.label,
            ingredients: ingredients ?? self.ingredients,
            servingsBase: servingsBase ?? self.servingsBase,
            activePrepTime: activePrepTime ?? self.activePrepTime,
            activePrepTimeOverride: activePrepTimeOverride ?? self.activePrepTimeOverride,
            totalTime: totalTime ?? self.totalTime,
            shelfLifeDays: shelfLifeDays ?? self.shelfLifeDays,
            rating: rating ?? self.rating,
            constraints: constraints ?? self.constraints,
            steps: steps ?? self.steps,
            video: video ?? self.video,
            videoURL: videoURL ?? self.videoURL,
            imageRef: imageRef ?? self.imageRef,
            notes: notes ?? self.notes)
    }
}
