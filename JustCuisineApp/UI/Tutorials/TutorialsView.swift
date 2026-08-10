import SwiftUI

/// Centre d'aide : relance du tutoriel de départ + guides détaillés.
///
/// Volontairement hors de `List` : un `NavigationLink` imbriqué dans une
/// grille au sein d'un `List` hérite malgré tout du chevron et des séparateurs
/// de ligne du style système, ce qui casse le rendu « grille d'icônes propre ».
/// En composant l'écran nous-mêmes (ScrollView + cartes `Theme.card`), on garde
/// le look natif tout en contrôlant chaque élément.
///
/// « Premiers pas » est isolé au-dessus de la grille : c'est le seul guide
/// pensé pour les débutants, les autres sont des guides avancés par sujet.
struct TutorialsView: View {
    @AppStorage("hasOnboarded") private var hasOnboarded = true

    private let columns = [
        GridItem(.flexible(), spacing: 4),
        GridItem(.flexible(), spacing: 4),
        GridItem(.flexible(), spacing: 4),
    ]

    /// Les cartes système (List insetGrouped) de l'app ont des coins nettement
    /// plus arrondis que `Theme.cardCorner` (14) ; on aligne ces cartes
    /// dessinées à la main sur ce rendu natif plus rond.
    private let cardCorner: CGFloat = 20

    private var advancedGuides: [TutorialArticle] {
        Tutorials.all.filter { $0.title != Tutorials.premierPas.title }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        hasOnboarded = false
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "play.rectangle")
                            Text("Revoir le tutoriel de départ")
                            Spacer()
                        }
                        .font(.subheadline).bold()
                        .foregroundStyle(Theme.accent)
                        .padding(14)
                        .background(Theme.card)
                        .clipShape(RoundedRectangle(cornerRadius: cardCorner, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Text("Relance la présentation initiale (planning, restes, liste de courses automatique, confidentialité).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }

                NavigationLink {
                    TutorialArticleView(article: Tutorials.premierPas)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: Tutorials.premierPas.systemImage)
                            .foregroundStyle(Theme.accent)
                        Text(Tutorials.premierPas.title)
                            .font(.subheadline).bold()
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption).foregroundStyle(.tertiary)
                    }
                    .padding(14)
                    .background(Theme.card)
                    .clipShape(RoundedRectangle(cornerRadius: cardCorner, style: .continuous))
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Guides avancés")
                        .font(.caption).bold()
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                        .padding(.horizontal, 4)

                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(advancedGuides) { article in
                            NavigationLink {
                                TutorialArticleView(article: article)
                            } label: {
                                folderTile(article)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                    .background(Theme.card)
                    .clipShape(RoundedRectangle(cornerRadius: cardCorner, style: .continuous))
                }
            }
            .padding(16)
        }
        .background(Theme.groupedBackground)
        .navigationTitle("Tutoriels & aide")
    }

    private func folderTile(_ article: TutorialArticle) -> some View {
        VStack(spacing: 6) {
            Image(systemName: article.systemImage)
                .font(.title3)
                .foregroundStyle(Theme.accent)
            Text(article.shortTitle)
                .font(.caption)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .padding(.vertical, 10)
        .padding(.horizontal, 4)
        // Sans ceci, VoiceOver annoncerait l'icône (nom du symbole SF) puis le
        // titre comme deux éléments séparés au lieu d'un seul bouton lisible.
        .accessibilityElement(children: .combine)
    }
}

/// Article de tutoriel — fiche détaillée en un seul flux markdown, sans cartes
/// empilées : plus digeste pour du contenu dense.
struct TutorialArticleView: View {
    let article: TutorialArticle

    private var attributedBody: AttributedString {
        (try? AttributedString(
            markdown: article.markdownBody,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(article.markdownBody)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                Text(attributedBody)
                    .font(.body)
                    .lineSpacing(4)
                    .textSelection(.enabled)
            }
            .padding(16)
        }
        .background(Theme.groupedBackground)
        .navigationTitle(article.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.accentSoft).frame(width: 52, height: 52)
                Image(systemName: article.systemImage).font(.title2).foregroundStyle(Theme.accent)
            }
            Text(article.summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
