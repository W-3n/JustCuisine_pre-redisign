import SwiftUI
import AVKit
import WebKit

/// Onboarding : page d'accueil (vidéo ou aperçu, voir `videoOrHero`) + pages
/// « comment ça marche » illustrées avec les mêmes maquettes que la
/// navigation réelle de l'app (Semaine, Courses, Restes, Réglages) + page
/// finale de choix (accès direct ou configuration rapide, voir
/// `QuickSetupView`). Bouton « Passer » toujours accessible, du début à la
/// toute fin (y compris pendant la configuration rapide) : gain de temps,
/// jamais un obstacle.
///
/// Les maquettes ci-dessous utilisent des données factices fixes (jamais
/// `AppEnvironment`) : elles restent identiques quel que soit l'état réel des
/// recettes/réglages de l'utilisateur, et fonctionnent dès la toute première
/// ouverture, avant qu'aucune recette n'ait été ajoutée.
struct OnboardingView: View {
    var onFinish: () -> Void
    @State private var page = 0
    @State private var showQuickSetup = false
    @State private var showVideoSheet = false

    // TODO: remplacer par le lien définitif de la vidéo de présentation une
    // fois montée (actuellement un lien de test pour vérifier l'intégration).
    private let previewVideoURL = URL(string: "https://www.youtube.com/watch?v=dQw4w9WgXcQ")!

    private enum MockupKind { case week, shopping, leftovers, settings, privacy }

    private struct InfoPage: Identifiable {
        let id = Int.random(in: 0...Int.max)
        let tabLabel: String
        let tabIcon: String
        let caption: String
        let mockup: MockupKind
    }

    private let pages: [InfoPage] = [
        InfoPage(tabLabel: String(localized: "Semaine"), tabIcon: "calendar", caption:
            String(localized: "Chaque semaine, JustCuisine génère vos repas à partir de VOS recettes, selon votre rythme et votre matériel."),
            mockup: .week),
        InfoPage(tabLabel: String(localized: "Courses"), tabIcon: "cart", caption:
            String(localized: "La liste de courses se construit toute seule à partir du planning, et s'envoie vers l'app Rappels en un tap."),
            mockup: .shopping),
        InfoPage(tabLabel: String(localized: "Restes"), tabIcon: "arrow.3.trianglepath", caption:
            String(localized: "Zéro gaspillage : l'app chaîne les ingrédients communs et prévoit un jour des restes pour vider le frigo."),
            mockup: .leftovers),
        InfoPage(tabLabel: String(localized: "Réglages"), tabIcon: "gearshape", caption:
            String(localized: "Matériel, budget, rythme de vie : tout s'adapte à votre quotidien, et reste modifiable à tout moment."),
            mockup: .settings),
        InfoPage(tabLabel: String(localized: "Confidentialité"), tabIcon: "lock.shield", caption:
            String(localized: "Aucune donnée ne quitte l'appareil. Pas de compte, pas de pub, pas de collecte."),
            mockup: .privacy),
    ]

    var body: some View {
        Group {
            if showQuickSetup {
                QuickSetupView(onFinish: onFinish)
            } else {
                introFlow
            }
        }
        .background(Theme.groupedBackground)
    }

    private var introFlow: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Passer ›") { onFinish() }
                    .foregroundStyle(Theme.accent)
            }
            .padding()

            // Points de pagination gérés à la main (plutôt que le style natif
            // `.page`) : placés entre le TabView et la zone de boutons, ils ne
            // risquent jamais de chevaucher le contenu d'une page (ex. le
            // texte de bas de page de `choicePage`).
            TabView(selection: $page) {
                welcomePage.tag(0)
                ForEach(Array(pages.enumerated()), id: \.offset) { index, item in
                    infoPage(item).tag(index + 1)
                }
                choicePage.tag(pages.count + 1)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            pageDots

            if page < pages.count + 1 {
                Button("Continuer") { withAnimation { page += 1 } }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding()
            } else {
                Color.clear.frame(height: 16)
            }
        }
        .sheet(isPresented: $showVideoSheet) {
            VideoPreviewSheet(url: previewVideoURL)
        }
    }

    private var pageDots: some View {
        HStack(spacing: 8) {
            ForEach(0...(pages.count + 1), id: \.self) { i in
                Capsule()
                    .fill(i == page ? Theme.accent : Theme.accent.opacity(0.25))
                    .frame(width: i == page ? 18 : 6, height: 6)
            }
        }
        .animation(.default, value: page)
        .padding(.top, 10)
    }

    private var welcomePage: some View {
        VStack(spacing: 18) {
            videoOrHero
            Text("Bienvenue dans JustCuisine").font(.title).bold().multilineTextAlignment(.center)
            Text("Votre générateur de menus personnel : chaque semaine, JustCuisine compose votre planning à partir de VOS recettes — celles que vous avez créées ou importées, pas un catalogue à parcourir.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
                .padding(.horizontal, 24)
            Text("Ajoutez vos recettes une fois, l'app s'occupe du reste chaque semaine.")
                .font(.footnote).multilineTextAlignment(.center).foregroundStyle(.secondary)
                .padding(.horizontal, 32)
            Spacer()
        }
        .padding(.top, 20)
    }

    private var choicePage: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "wand.and.stars").font(.system(size: 56)).foregroundStyle(Theme.accent)
            Text("Une dernière chose").font(.title2).bold()
            Text("Vous pouvez accéder à l'app tout de suite, ou prendre deux minutes pour l'adapter à votre quotidien (matériel, budget, jour de courses…).")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
                .padding(.horizontal, 30)

            VStack(spacing: 12) {
                Button {
                    showQuickSetup = true
                } label: {
                    Label("Configuration rapide (2 min)", systemImage: "slider.horizontal.3")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button("Accéder directement à l'app") { onFinish() }
                    .foregroundStyle(Theme.accent)
            }
            .padding(.horizontal, 30)

            Spacer()

            Text("Ces réglages restent modifiables à tout moment depuis Réglages.")
                .font(.footnote).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 30)
        }
    }

    @ViewBuilder private var videoOrHero: some View {
        if let url = Bundle.main.url(forResource: "onboarding", withExtension: "mp4") {
            VideoPlayer(player: AVPlayer(url: url))
                .frame(height: 260)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.horizontal, 20)
        } else {
            // Pas de vidéo embarquée dans le bundle : on propose un aperçu de
            // présentation externe (lien de test, voir `previewVideoURL`) —
            // le « comment ça marche » lui-même est couvert par les pages
            // suivantes (maquettes de l'app), pas besoin d'un second tuto.
            Button { showVideoSheet = true } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Theme.accentSoft)
                    Image(systemName: "fork.knife.circle.fill").font(.system(size: 64)).foregroundStyle(Theme.accent)
                    VStack {
                        Spacer()
                        Label("Voir la présentation", systemImage: "play.circle.fill")
                            .font(.subheadline).bold()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Theme.accent, in: Capsule())
                            .padding(.bottom, 14)
                    }
                }
                .frame(height: 220)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
        }
    }

    // MARK: - Pages « comment ça marche » (maquettes de l'app réelle)

    private func infoPage(_ item: InfoPage) -> some View {
        VStack(spacing: 16) {
            Label(item.tabLabel, systemImage: item.tabIcon)
                .font(.headline).foregroundStyle(Theme.accent)

            mockup(item.mockup)
                .padding(16)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: Theme.cardCorner, style: .continuous))
                .padding(.horizontal, 24)

            Text(item.caption)
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
                .padding(.horizontal, 30)

            Spacer()
        }
        .padding(.top, 24)
    }

    @ViewBuilder
    private func mockup(_ kind: MockupKind) -> some View {
        switch kind {
        case .week: weekMockup
        case .shopping: shoppingMockup
        case .leftovers: leftoversMockup
        case .settings: settingsMockup
        case .privacy: privacyMockup
        }
    }

    // MARK: - Maquettes (données factices, illustration uniquement)

    private var weekMockup: some View {
        VStack(spacing: 10) {
            mockMealRow(day: String(localized: "Lundi"), meal: String(localized: "Midi"), title: String(localized: "Poulet rôti & légumes"))
            mockMealRow(day: String(localized: "Lundi"), meal: String(localized: "Soir"), title: String(localized: "Pâtes carbonara"))
            mockMealRow(day: String(localized: "Mardi"), meal: String(localized: "Midi"), title: String(localized: "Riz sauté aux légumes"))
        }
    }

    private func mockMealRow(day: String, meal: String, title: String) -> some View {
        HStack {
            Text("\(day) · \(meal)")
                .font(.caption).foregroundStyle(.secondary)
                .frame(width: 92, alignment: .leading)
            Text(title).font(.subheadline).bold()
            Spacer()
        }
    }

    private var shoppingMockup: some View {
        VStack(spacing: 10) {
            mockShoppingRow(checked: true, name: String(localized: "Poulet (1 kg)"))
            mockShoppingRow(checked: false, name: String(localized: "Pâtes (500 g)"))
            mockShoppingRow(checked: false, name: String(localized: "Parmesan"))
        }
    }

    private func mockShoppingRow(checked: Bool, name: String) -> some View {
        HStack {
            Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(checked ? Theme.ok : .secondary)
            Text(name).font(.subheadline)
                .strikethrough(checked, color: .secondary)
                .foregroundStyle(checked ? .secondary : .primary)
            Spacer()
        }
    }

    private var leftoversMockup: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Riz sauté").font(.subheadline).bold()
                Text("Couverture : 80 % de vos restes").font(.caption).foregroundStyle(Theme.ok)
            }
            // NB: "Riz sauté" / "Couverture : 80 % de vos restes" ci-dessus sont
            // des littéraux passés directement à Text(...) : déjà localisables
            // automatiquement (clé = texte source), aucun changement nécessaire.
            Spacer()
            Image(systemName: "arrow.3.trianglepath").foregroundStyle(Theme.accent)
        }
    }

    private var settingsMockup: some View {
        HStack(spacing: 18) {
            mockSettingIcon("stove", String(localized: "Équipement"))
            mockSettingIcon("eurosign.circle", String(localized: "Budget"))
            mockSettingIcon("calendar", String(localized: "Calendrier"))
        }
        .frame(maxWidth: .infinity)
    }

    private var privacyMockup: some View {
        HStack(spacing: 18) {
            mockSettingIcon("lock.shield", String(localized: "100 % local"))
            mockSettingIcon("person.crop.circle.badge.xmark", String(localized: "Pas de compte"))
            mockSettingIcon("hand.raised.slash", String(localized: "Pas de pub"))
        }
        .frame(maxWidth: .infinity)
    }

    private func mockSettingIcon(_ icon: String, _ label: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.title2).foregroundStyle(Theme.accent)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Aperçu vidéo de présentation de l'app, en attendant `onboarding.mp4` dans
/// le bundle (voir `previewVideoURL` — lien de test à remplacer).
///
/// Charger directement l'URL « embed » comme navigation de premier niveau
/// dans une `WKWebView` déclenche une erreur YouTube (153, « configuration du
/// lecteur ») : l'API embed de YouTube exige une page hôte avec une origine
/// https cohérente. On enveloppe donc l'iframe dans une page HTML minimale,
/// chargée avec `baseURL` défini — ce qui donne à YouTube une origine valide
/// et corrige l'erreur. Un bouton Safari reste en secours en cas d'échec.
private struct VideoPreviewSheet: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            Group {
                if let videoID {
                    YouTubeEmbedWebView(videoID: videoID)
                } else {
                    // Lien non reconnu comme une vidéo YouTube : bascule directe sur Safari.
                    ContentUnavailableView("Aperçu indisponible", systemImage: "play.slash",
                                            description: Text("Ouvrez la vidéo dans Safari."))
                }
            }
            .navigationTitle("Découvrir JustCuisine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { openURL(url) } label: {
                        Image(systemName: "safari")
                    }
                }
            }
        }
    }

    /// Extrait l'identifiant de la vidéo, que le lien soit au format
    /// `watch?v=…` ou `youtu.be/…` (pour rester robuste au lien définitif à
    /// venir, quel que soit son format).
    private var videoID: String? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        if let v = components.queryItems?.first(where: { $0.name == "v" })?.value { return v }
        if url.host?.contains("youtu.be") == true {
            return url.pathComponents.filter { $0 != "/" }.first
        }
        return nil
    }
}

private struct YouTubeEmbedWebView: UIViewRepresentable {
    let videoID: String

    func makeUIView(context: Context) -> WKWebView {
        // `allowsInlineMediaPlayback` se règle sur la configuration, pas sur
        // la WKWebView elle-même (sans quoi la vidéo s'ouvrirait en plein
        // écran au lieu de rester dans la feuille).
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.scrollView.isScrollEnabled = false
        webView.isOpaque = false
        webView.backgroundColor = .black
        loadEmbed(in: webView)
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    private func loadEmbed(in webView: WKWebView) {
        let html = """
        <html><head>
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
        <style>html,body{margin:0;padding:0;background:#000;height:100%;}
        iframe{position:fixed;top:0;left:0;width:100%;height:100%;border:0;}</style>
        </head><body>
        <iframe src="https://www.youtube.com/embed/\(videoID)?playsinline=1&autoplay=1&rel=0"
                allow="autoplay; encrypted-media; picture-in-picture" allowfullscreen></iframe>
        </body></html>
        """
        // `baseURL` donne à la page une origine https réelle : c'est ce qui
        // manque quand on charge l'URL embed directement, et qui cause
        // l'erreur 153 côté YouTube.
        webView.loadHTMLString(html, baseURL: URL(string: "https://www.youtube.com"))
    }
}
