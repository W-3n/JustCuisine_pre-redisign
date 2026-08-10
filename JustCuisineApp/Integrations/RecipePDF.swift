import SwiftUI
import UIKit
import JustCuisineKit

// MARK: - Fiche PDF d'une recette (partage vers non-utilisateurs)
//
// Rendu 100 % natif via ImageRenderer (iOS 16+) vers un contexte PDF. Une page
// par recette, dimensionnée à son contenu (largeur A4). Lisible et imprimable.

/// Page de fiche recette (mise en page claire, fond blanc pour l'impression).
struct RecipePDFPage: View {
    let recipe: Recipe
    let nameFor: (UUID) -> String

    private static let pageWidth: CGFloat = 595   // A4 en points (72 dpi)

    private var v: RecipeVariant { recipe.activeVariant }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(recipe.name).font(.system(size: 26, weight: .bold))

            HStack(spacing: 18) {
                meta(String(localized: "Portions"), "\(v.servingsBase)")
                meta(String(localized: "Actif"), v.effectiveActivePrep.display)
                meta(String(localized: "Total"), v.totalTime.display)
                if let s = v.shelfLifeDays { meta(String(localized: "Conservation"), "\(s) j") }
            }

            if !recipe.tags.isEmpty {
                Text(recipe.tags.sorted().joined(separator: " · "))
                    .font(.footnote).foregroundStyle(.secondary)
            }

            Divider()
            Text("Ingrédients").font(.headline)
            ForEach(Array(v.ingredients.enumerated()), id: \.offset) { _, ri in
                Text("•  \(nameFor(ri.ingredientID)) — \(ri.quantity.display)").font(.system(size: 13))
            }

            if !v.steps.isEmpty {
                Divider()
                Text("Étapes").font(.headline)
                ForEach(Array(v.steps.enumerated()), id: \.offset) { i, step in
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(i + 1).  \(step.instruction)").font(.system(size: 13))
                        if let e = step.explanation, let why = e.importance, !why.isEmpty {
                            Text(String(format: String(localized: "Pourquoi : %@"), why))
                                .font(.system(size: 11)).italic().foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if let notes = v.notes, !notes.isEmpty {
                Divider()
                Text("Notes").font(.headline)
                Text(notes).font(.system(size: 13)).italic()
            }

            Spacer(minLength: 8)
            Text("Fiche générée par JustCuisine").font(.system(size: 10)).foregroundStyle(.secondary)
        }
        .padding(32)
        .frame(width: Self.pageWidth, alignment: .leading)
        .background(Color.white)
        .foregroundStyle(.black)
    }

    private func meta(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title.uppercased()).font(.system(size: 9)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 13, weight: .semibold))
        }
    }
}

@MainActor
enum RecipePDFRenderer {
    private static let pageWidth: CGFloat = 595

    /// Génère un PDF multi-pages (une recette par page). `nil` si échec.
    ///
    /// `async` : rend chaque page puis cède la main (`Task.yield()`) avant de
    /// passer à la suivante. Le rendu SwiftUI (`ImageRenderer`) doit rester sur
    /// le MainActor, mais cette pause entre les pages permet à l'interface de
    /// continuer à répondre (indicateur de progression, animations) au lieu de
    /// geler d'un bloc pendant tout le partage — perceptible dès quelques
    /// dizaines de recettes partagées en une fois.
    static func makePDF(recipes: [Recipe], nameFor: @escaping (UUID) -> String) async -> Data? {
        guard !recipes.isEmpty else { return nil }
        let pdfData = NSMutableData()
        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData) else { return nil }
        var defaultBox = CGRect(x: 0, y: 0, width: pageWidth, height: 842)
        guard let ctx = CGContext(consumer: consumer, mediaBox: &defaultBox, nil) else { return nil }

        for recipe in recipes {
            let page = RecipePDFPage(recipe: recipe, nameFor: nameFor)
            let renderer = ImageRenderer(content: page)
            renderer.proposedSize = ProposedViewSize(width: pageWidth, height: nil)
            renderer.render { size, drawInContext in
                let height = max(842, ceil(size.height))
                let box = CGRect(x: 0, y: 0, width: pageWidth, height: height)
                let pageInfo: [String: Any] = [kCGPDFContextMediaBox as String: box]
                ctx.beginPDFPage(pageInfo as CFDictionary)
                drawInContext(ctx)
                ctx.endPDFPage()
            }
            await Task.yield()
        }
        ctx.closePDF()
        return pdfData as Data
    }
}
