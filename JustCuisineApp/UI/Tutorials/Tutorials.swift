import Foundation

// MARK: - Contenu des tutoriels approfondis
//
// ⚠️ À TENIR À JOUR : à chaque évolution de l'app, mettre à jour / compléter ces
// articles pour qu'ils décrivent fidèlement toutes les fonctions (y compris
// l'usage dans Raccourcis / Siri / la feuille de partage).
// Version du contenu : 1.10
//
// Localisation : `title`, `shortTitle`, `summary` et le contenu des sections
// sont des `String` déjà résolues (via `String(localized:)`) à l'instant où
// ces constantes sont construites, en piochant dans Localizable.xcstrings.
// Comme ce sont ensuite de simples valeurs affichées avec `Text(variable)`,
// SwiftUI ne peut pas les relocaliser lui-même : la traduction doit avoir
// lieu ici, à la source.

struct TutorialSection: Identifiable {
    let id = UUID()
    let heading: String
    let body: String
}

struct TutorialArticle: Identifiable {
    let id = UUID()
    let title: String
    let systemImage: String
    /// Libellé court pour la grille d'icônes — le titre complet, souvent long,
    /// reste réservé à l'en-tête de la fiche détaillée.
    let shortTitle: String
    let summary: String
    let sections: [TutorialSection]

    /// Contenu fusionné en un seul bloc markdown (titres de section en gras, un
    /// seul flux de lecture — pas de découpage en cartes).
    var markdownBody: String {
        sections
            .map { "**\($0.heading)**\n\n\($0.body)" }
            .joined(separator: "\n\n")
    }
}

enum Tutorials {
    static let contentVersion = "1.9"

    static let all: [TutorialArticle] = [
        premierPas,
        recettes,
        semaine,
        planification,
        equipement,
        coursesBudget,
        restes,
        inventaire,
        importExport,
        raccourcis,
    ]

    // MARK: Articles

    static let premierPas = TutorialArticle(
        title: String(localized: "Premiers pas"),
        systemImage: "sparkles",
        shortTitle: String(localized: "Premiers pas"),
        summary: String(localized: "Le principe de JustCuisine en deux minutes."),
        sections: [
            .init(heading: String(localized: "L'idée"),
                  body: String(localized: "Vous saisissez vos recettes une fois. À partir d'elles et de vos réglages (calendrier, équipement, convives), l'app génère automatiquement les repas de la semaine, puis en déduit la liste de courses et la gestion des restes. Tout est 100 % local : aucune donnée ne quitte l'appareil, pas de compte, pas de publicité.")),
            .init(heading: String(localized: "Le parcours type"),
                  body: String(localized: "1) Ajoutez quelques recettes dans l'onglet Inventaire (Recettes). 2) Réglez votre calendrier et votre équipement dans Réglages. 3) Ouvrez l'onglet Semaine et touchez « Générer ». 4) Consultez l'onglet Courses et envoyez la liste vers Rappels.")),
            .init(heading: String(localized: "Rien ne change sans vous"),
                  body: String(localized: "Le planning ne se régénère jamais tout seul : ni en quittant les réglages, ni en rouvrant l'app. Les recettes proposées ne changent que si vous touchez « Régénérer » (↻) ou « Créer » dans la feuille de génération.")),
        ])

    static let recettes = TutorialArticle(
        title: String(localized: "Créer et gérer vos recettes"),
        systemImage: "book",
        shortTitle: String(localized: "Recettes"),
        summary: String(localized: "Versions A/B, favoris, tags, icône, photo, vidéo, étapes « Pourquoi ? », recettes de base."),
        sections: [
            .init(heading: String(localized: "Créer une recette"),
                  body: String(localized: "Onglet Inventaire (Recettes) → bouton +. Renseignez le nom, les ingrédients (quantité + unité), les deux durées (temps actif réel et temps total), la conservation, éventuellement les étapes et une note. Un appui long sur une recette (ou le glissement) donne accès à Modifier, Décliner, Favori, Archiver, Supprimer.")),
            .init(heading: String(localized: "Étapes & explications « Pourquoi ? »"),
                  body: String(localized: "Chaque étape se saisit dans une liste : ajoutez, réordonnez ou supprimez des étapes, et donnez à chacune une durée facultative. Sous une étape, « Ajouter Pourquoi ? » ouvre une fiche pédagogique optionnelle : pourquoi l'étape est importante, ce qui se passe (phénomène culinaire/chimique), les signes de réussite, les erreurs fréquentes, des conseils, des variantes et des substitutions. Tout est facultatif — ne remplissez que ce qui vous semble utile.")),
            .init(heading: String(localized: "Lire une recette avec « Pourquoi ? »"),
                  body: String(localized: "Sur la page d'une recette, la lecture reste normale : les étapes s'enchaînent sans distraction. Un discret « ? » n'apparaît qu'en face des étapes qui portent une explication ; touchez-le pour la dérouler, touchez-le à nouveau pour la replier. Si vous voulez seulement cuisiner, vous pouvez l'ignorer complètement. Les recettes de base fournies avec l'app en contiennent déjà pour plusieurs étapes.")),
            .init(heading: String(localized: "Versions A/B"),
                  body: String(localized: "Une même recette peut avoir plusieurs versions (ex. « Doux » / « Épicé »). Utilisez « Décliner » pour créer une version à partir d'une autre. Dans la page recette, choisissez la version affichée, définissez la version par défaut (celle que le moteur utilise) ou supprimez une version. Photo, vidéo et lien vidéo sont propres à chaque version.")),
            .init(heading: String(localized: "Icône, photo et vidéo"),
                  body: String(localized: "Donnez une identité visuelle à la recette : une icône (emoji du clavier ou symbole Apple bleu), et/ou une photo choisie via le sélecteur privé d'Apple (aucune permission demandée, seules les photos choisies sont accessibles). Vous pouvez aussi joindre une vidéo locale et/ou un lien vidéo externe (YouTube, Instagram…). L'icône et la photo apparaissent dans la liste et sur la page Semaine.")),
            .init(heading: String(localized: "Classer avec des tags (dossiers)"),
                  body: String(localized: "Les tags remplacent les dossiers : une même recette peut porter plusieurs tags et apparaître dans plusieurs « dossiers » sans duplication. Créez une hiérarchie avec « / » (ex. « plat/viande »). En haut de l'onglet Inventaire (Recettes), la barre de tags se parcourt comme des dossiers : touchez « plat » (un chevron › signale qu'il contient des sous-tags) pour n'afficher que ses sous-tags (« viande », « poisson »…) et masquer le reste. Le chip « ‹ » revient au niveau précédent, « Tous » réaffiche tout. Filtrer sur un tag parent affiche aussi les recettes de ses sous-tags.")),
            .init(heading: String(localized: "Filtres avancés (tags combinés, note, temps…)"),
                  body: String(localized: "Pour une recherche plus fine que la barre de tags, menu « … » (en haut à droite de l'onglet Recettes) → « Filtres avancés… ». Vous pouvez combiner : plusieurs tags à inclure (au moins un, ou tous à la fois), des tags à exclure, une note minimale, un temps ACTIF maximum (le temps où vous êtes aux fourneaux) et/ou un temps TOTAL maximum (temps de prod : actif + attente/cuisson passive, du début à l'assiette) — les deux se réglent indépendamment et se cumulent si vous les activez ensemble —, l'origine (recettes de base / personnelles), « se mange froide » et « se mange sans avoir été conservée au frigo », et les favoris. Exemple : tous les sandwichs (tag) prêts en 5 min actifs, hors recettes de base, se mangeant sans avoir été conservés au frigo. Le bouton « … » se colore quand un filtre est actif, et affiche le nombre de critères ; « Réinitialiser » l'efface. La recherche par nom (en haut) et le filtre par tag simple restent disponibles en complément.")),
            .init(heading: String(localized: "Recettes de base vs vos recettes"),
                  body: String(localized: "Les recettes fournies avec l'app portent un badge « Base » et sont marquées comme recettes de base. Le menu de filtre (en haut à droite de l'onglet Recettes) permet de les masquer d'un geste, ou de toutes les supprimer en une action — vos recettes personnelles restent intactes. Pratique pour ne garder que vos créations. Vous pouvez les réafficher à tout moment (tant que vous ne les avez pas supprimées).")),
            .init(heading: String(localized: "La bibliothèque pédagogique"),
                  body: String(localized: "Sous le tag « Recettes de base/Pédagogiques » se trouve une petite bibliothèque de recettes de référence, variées et vraiment bonnes, qui s'enrichira au fil des versions. Chacune enseigne au moins une technique via la section « Pourquoi ? » : réaction de Maillard (steak poêlé), repos et rôtissage (poulet au four), mijotage et collagène (bœuf mijoté), émulsion (vinaigrette), marinade (poulet Air Fryer), maîtrise de la chaleur (œufs brouillés), cuisson par absorption (riz pilaf), liaison et onctuosité (velouté), assemblage transportable (wrap), cuisson douce (saumon au micro-ondes). Les instructions restent courtes ; la théorie est réservée au « Pourquoi ? ».")),
            .init(heading: String(localized: "Sélection multiple (native)"),
                  body: String(localized: "Appui long sur une recette → « Sélectionner » (ou menu « … » → « Sélectionner ») fait apparaître les cercles de sélection iOS. Cochez plusieurs recettes, ou glissez à deux doigts sur la liste pour en sélectionner rapidement une série. Vous pouvez alors les partager (JustCuisine ou PDF) ou les supprimer d'un geste. « Terminé » quitte le mode sélection.")),
            .init(heading: String(localized: "Tags système (automatiques)"),
                  body: String(localized: "Deux tags spéciaux apparaissent dans la barre de tags sans que vous ayez à les gérer : « Non noté » (recettes sans note, dont les recettes de base et les recettes importées) et « Ajout récent » (recettes créées ou importées récemment). Ils se mettent à jour tout seuls : « Non noté » disparaît dès que vous notez la recette. Pratique pour retrouver ce qui vient d'arriver ou ce qu'il reste à évaluer.")),
            .init(heading: String(localized: "La note influence les menus"),
                  body: String(localized: "La note (les étoiles) n'est pas qu'un rappel : elle oriente la génération des menus. Une recette bien notée a plus de chances d'être proposée, une recette mal notée moins ; les recettes « Non noté » gardent un léger avantage pour être découvertes. La note ne fait qu'ajuster le score — les critères de fond (ingrédients disponibles, restes, péremption, équipement, budget, diversité) restent prioritaires. Au fil de vos évaluations, la semaine se rapproche donc naturellement de vos goûts, tout en continuant à vous faire découvrir les recettes encore jamais notées.")),
        ])

    static let semaine = TutorialArticle(
        title: String(localized: "La semaine : générer et ajuster"),
        systemImage: "calendar",
        shortTitle: String(localized: "La semaine"),
        summary: String(localized: "Génération, régénération, accès à la recette, modification d'un repas."),
        sections: [
            .init(heading: String(localized: "Générer / régénérer"),
                  body: String(localized: "Dans l'onglet Semaine, « Générer » (baguette) ouvre les options (convives, anti-redondance, plat unique par jour) puis crée le planning. « Régénérer » (↻) propose une autre combinaison cohérente avec vos préférences. Le moteur privilégie les recettes qui partagent des ingrédients tout en gardant de la diversité, et respecte la péremption.")),
            .init(heading: String(localized: "Voir une recette"),
                  body: String(localized: "Touchez un repas pour ouvrir la page de la recette liée, avec toutes ses fonctions (versions, photo/vidéo, modifier…).")),
            .init(heading: String(localized: "Modifier un repas"),
                  body: String(localized: "Faites glisser un repas vers la gauche pour révéler le bouton crayon : il permet de remplacer le plat de ce jour. La feuille de remplacement propose une recherche par nom et le même bouton « Filtres avancés » (tags combinés, note, temps, origine…) que l'onglet Recettes, pour retrouver vite une alternative dans une longue bibliothèque. La modification réajuste automatiquement les restes et la liste de courses, sans toucher au reste de la semaine.")),
            .init(heading: String(localized: "Jour des restes"),
                  body: String(localized: "Un créneau peut être dédié aux restes (par défaut vendredi midi) : l'app y combine plusieurs plats pour vider le frigo, et peut proposer d'avancer d'un jour si un plat risque de périmer.")),
        ])

    static let planification = TutorialArticle(
        title: String(localized: "Personnaliser la planification"),
        systemImage: "slider.horizontal.3",
        shortTitle: String(localized: "Planification"),
        summary: String(localized: "Calendrier, créneaux, petit-déjeuner, convives, redondance."),
        sections: [
            .init(heading: String(localized: "Calendrier & créneaux"),
                  body: String(localized: "Réglages → Calendrier & créneaux. Choisissez le jour des courses (la semaine « glisse » à partir de là), activez les créneaux Matin / Midi / Soir jour par jour, et indiquez les repas pris à l'extérieur. Vous pouvez aussi désigner le créneau « jour des restes ».")),
            .init(heading: String(localized: "Petit-déjeuner"),
                  body: String(localized: "Réglages → Petit-déjeuner : aucun (certaines personnes ne mangent pas le matin), le même chaque jour, ou une sélection automatique parmi une liste (rotation). Taguez vos recettes du matin « petit-déj » : elles ne sont alors pas proposées à midi/soir. Un réglage permet de l'autoriser quand même (ex. céréales au dîner). Les jours concernés se choisissent via le créneau Matin du calendrier.")),
            .init(heading: String(localized: "Filtre du menu de la semaine"),
                  body: String(localized: "Réglages → Filtre du menu : restreint les recettes candidates aux repas midi/soir générés automatiquement, avec les mêmes critères que les filtres avancés de l'onglet Recettes (tags à inclure/exclure, note minimale, temps, origine, conservation). Utile par exemple pour exclure un tag « apéro » du menu de la semaine, ou n'y proposer que des recettes notées au moins 3 étoiles. C'est le même mécanisme que le réglage « Autoriser ces recettes aux repas midi/soir » du petit-déjeuner ci-dessus : les deux écrans agissent sur le même filtre (exclusion du tag petit-déj), donc toujours cohérents entre eux — changer l'un se reflète immédiatement dans l'autre. Prend effet à la prochaine génération ou régénération du planning, jamais rétroactivement.")),
            .init(heading: String(localized: "Règles de génération"),
                  body: String(localized: "Convives par défaut (modifiable aussi pour un jour), « éviter la redondance » (ne pas manger le même plat d'affilée), « un plat unique par jour » (midi et soir identiques), et la durée de conservation par défaut.")),
            .init(heading: String(localized: "Comment le moteur choisit"),
                  body: String(localized: "Chaque recette réalisable reçoit un score : le moteur privilégie celles qui réutilisent des ingrédients déjà prévus (moins de gaspillage et de courses), respectent la péremption, votre équipement et votre budget, tout en gardant de la diversité. Votre note vient ensuite ajuster ce score : les recettes appréciées remontent, les moins aimées descendent, et les recettes « Non noté » gardent un léger bonus de découverte. Les critères de fond restent toujours prioritaires sur la note.")),
        ])

    static let equipement = TutorialArticle(
        title: String(localized: "Équipement & repas froids"),
        systemImage: "stove",
        shortTitle: String(localized: "Équipement"),
        summary: String(localized: "Adapter les suggestions à votre matériel."),
        sections: [
            .init(heading: String(localized: "Trois axes"),
                  body: String(localized: "Réglages → Équipement : la cuisine à la maison (four, plaques, micro-ondes, airfryer… en multi-sélection), la conservation là où vous mangez, et le réchauffage sur place (multi-sélection : micro-ondes et/ou four ; aucun coché = repas froid obligatoire).")),
            .init(heading: String(localized: "Temps passé hors du frigo"),
                  body: String(localized: "Trois situations, parce que la vraie vie n'est pas « frigo ou rien ». « Frigo sur place » : vous rangez le plat au frais en arrivant. « Une demi-journée » : le plat sort du frigo le matin et se mange le midi, dans une boîte ordinaire (4 à 6 h hors du froid, sans glacière) — les plats à conserver au frais restent proposés. « Toute la journée » : le plat reste à température ambiante du matin au soir, et les recettes marquées « doit rester au frais » sont alors écartées des repas à l'extérieur. C'est une DURÉE que vous décrivez, pas un contenant : boîte en verre, boîte plastique ou sac isotherme, cela ne change rien au réglage.")),
            .init(heading: String(localized: "Ce que « une demi-journée » suppose"),
                  body: String(localized: "À savoir, pour choisir en connaissance de cause : les recommandations sanitaires situent la zone à risque entre 4 et 63 °C et conseillent de ne pas y laisser un plat cuisiné plus de 2 h — la restauration retenant 4 h cumulées comme limite haute. Un plat sorti à 8 h et mangé à 12 h 30 est donc juste à la limite ; au-delà, on s'en éloigne, surtout pour la viande, le poisson, le riz, les œufs et la crème, et d'autant plus en été ou dans une pièce chauffée. En pratique, un plat sorti bien froid du réfrigérateur, dans une boîte fermée et un sac laissé à l'ombre, se réchauffe lentement ; un simple pain de glace (quelques euros, pas besoin de glacière) remet la marge du bon côté. JustCuisine ne vous impose rien : il applique le réglage que vous choisissez.")),
            .init(heading: String(localized: "Filtrage automatique"),
                  body: String(localized: "Ces réglages ne s'appliquent qu'aux repas marqués « Extérieur » dans votre calendrier, et ne filtrent que sur ce qu'une recette DÉCLARE (onglet Recettes → Modifier → « Repas à l'extérieur » : se mange froide, se transporte bien, doit être réchauffée, doit rester au frais). Une recette qui ne déclare rien reste supposée réalisable et n'est jamais écartée.")),
        ])

    static let coursesBudget = TutorialArticle(
        title: String(localized: "Liste de courses automatique & budget"),
        systemImage: "cart",
        shortTitle: String(localized: "Courses & budget"),
        summary: String(localized: "La liste se construit seule ; budget et conditionnement optionnels."),
        sections: [
            .init(heading: String(localized: "Liste automatique"),
                  body: String(localized: "Dès qu'un planning est généré, la liste de courses est calculée automatiquement à partir des recettes et du nombre de convives, regroupée par catégorie (Boulangerie, Crèmerie, Fruits & légumes…). Aucune saisie manuelle.")),
            .init(heading: String(localized: "Cocher ses articles"),
                  body: String(localized: "Chaque ligne a une case à cocher : une fois l'article dans le chariot, cochez-le pour en faire une VRAIE liste de courses au magasin. Purement visuel — ça n'affecte jamais le planning, le calcul des courses ni le budget. Les coches sont remises à zéro à la génération d'un nouveau planning (nouvelle semaine), mais survivent à une simple modification de repas ou à un redémarrage de l'app.")),
            .init(heading: String(localized: "Ajouter un article directement"),
                  body: String(localized: "Le bouton « + » en haut de l'onglet Courses ouvre le sélecteur d'ingrédient (avec possibilité d'en créer un nouveau), puis une quantité à saisir : l'article rejoint la section « Ajouts manuels », sans passer par « Cuisiner mon frigo ».")),
            .init(heading: String(localized: "Fiche d'un ingrédient (photo, prix…)"),
                  body: String(localized: "Touchez un article n'importe où sur sa ligne (pas seulement le texte) pour ouvrir sa fiche : nom, catégorie, icône/emoji, photo (si renseignée, toujours la même semaine après semaine), prix indicatif, conditionnement, notes. Uniquement en LECTURE SEULE — aucun risque de modifier l'ingrédient par erreur en faisant vos courses. Un bouton « Modifier » explicite ouvre l'édition complète si besoin. Touchez la photo pour l'agrandir et zoomer (pincer, double-tap) via l'aperçu système.")),
            .init(heading: String(localized: "Inventaire toujours déduit"),
                  body: String(localized: "Ce que vous déclarez dans l'inventaire (Inventaire ▸ Ingrédients) est toujours retiré des courses : les restes et ce que vous avez déjà ne sont jamais rachetés. Plus besoin d'activer une option pour cela — c'est automatique.")),
            .init(heading: String(localized: "Budget & prix par défaut"),
                  body: String(localized: "Chaque ingrédient possède un prix indicatif par défaut, modifiable (Inventaire ▸ Ingrédients ▸ un ingrédient ▸ « Prix indicatif », saisi par kg, litre ou pièce selon l'ingrédient). Activez « Limiter le budget hebdomadaire » dans Réglages → Budget pour estimer le coût de la semaine : l'app calcule le total quelle que soit l'unité utilisée dans vos recettes, avec conversion automatique (g↔kg, ml↔l), et privilégie les recettes moins coûteuses quand la limite est atteinte.")),
            .init(heading: String(localized: "Conditionnement magasin (facultatif)"),
                  body: String(localized: "Toujours dans Réglages → Budget : activez le conditionnement magasin pour arrondir aux paquets vendus. La quantité s'affiche alors avec le nombre de paquets (ex. besoin de 300 g, paquets de 200 g → « 300 g (2 paquets) »), et le coût utilise le prix au paquet quand il est renseigné. Sans cette option, l'app affiche simplement la quantité nécessaire et estime le coût à partir du prix à l'unité.")),
        ])

    static let restes = TutorialArticle(
        title: String(localized: "Les restes & le prompt IA"),
        systemImage: "arrow.3.trianglepath",
        shortTitle: String(localized: "Restes & IA"),
        summary: String(localized: "Vider le frigo et générer une idée de recette."),
        sections: [
            .init(heading: String(localized: "Inventaire des restes"),
                  body: String(localized: "L'onglet Restes liste ce qui reste à écouler (plats du jour des restes) et les ingrédients « réserve » restants (beurre, sel…), qui ne sont pas comptés comme un plat. Ce statut se règle sur la fiche de l'ingrédient (Inventaire ▸ Ingrédients ▸ « Modifier » ▸ toggle « Réserve »).")),
            .init(heading: String(localized: "Prompt « idée recette »"),
                  body: String(localized: "Le bouton « Générer un prompt » compose un texte prêt à coller dans un LLM externe (ChatGPT, Claude, Apple Intelligence…) avec vos restes, votre équipement et vos contraintes de temps. Aucun LLM n'est embarqué : l'app reste légère et privée. Le prompt est aussi copiable via un raccourci Siri.")),
            .init(heading: String(localized: "Réponse en JSON, import automatique"),
                  body: String(localized: "Le prompt demande désormais au LLM de répondre au format JSON de JustCuisine. Vous n'avez rien à comprendre à ce format : dans la feuille du prompt, une zone « Coller la réponse du LLM » accepte le texte renvoyé (même s'il contient des phrases autour), et le bouton « Importer la recette » crée la recette automatiquement, avec ses ingrédients, temps, tags et note. La recette apparaît dans l'onglet Inventaire.")),
            .init(heading: String(localized: "Deux profils, une seule app"),
                  body: String(localized: "Profil classique : copiez le prompt, collez-le dans votre IA, recollez la réponse — l'app fait le reste, sans jargon. Profil avancé : le même JSON alimente des automatisations Raccourcis (voir l'article Raccourcis) pour enchaîner inventaire → prompt → IA → création de recette → ajout au planning, sans intervention manuelle.")),
        ])

    static let inventaire = TutorialArticle(
        title: String(localized: "Inventaire & « cuisiner mon frigo »"),
        systemImage: "refrigerator",
        shortTitle: String(localized: "Inventaire"),
        summary: String(localized: "Déclarez vos ingrédients et trouvez des recettes réalisables."),
        sections: [
            .init(heading: String(localized: "Déclarer votre inventaire"),
                  body: String(localized: "Onglet Inventaire → sélecteur « Ingrédients » en haut : la liste est regroupée par catégorie (Boulangerie, Crèmerie, Fruits & légumes…), comme l'onglet Courses. Touchez un ingrédient pour ouvrir sa fiche de consultation (quantité en stock, prix, photo…) ; un bouton « Modifier » explicite ouvre l'édition (quantité, prix, catégorie…) — aucun risque de changer un ingrédient par erreur en consultant sa fiche. Le bouton « + » crée un nouvel ingrédient (avec unité et prix).")),
            .init(heading: String(localized: "Modifier une quantité met tout à jour"),
                  body: String(localized: "Quand vous ajustez la quantité réellement présente dans votre frigo, l'app recalcule aussitôt, sans changer votre menu : la liste de courses (ce que vous avez déjà n'est pas racheté), le budget estimé et les restes disponibles reflètent immédiatement la modification. Et à la prochaine génération, le moteur privilégie les recettes qui utilisent ce que vous avez déjà en stock — moins de courses, moins de gaspillage. Le menu de la semaine, lui, ne change que si vous touchez « Régénérer ». Cet inventaire allège toujours les courses et est réutilisé d'une génération à l'autre : les restes et ingrédients non consommés restent disponibles pour les semaines suivantes.")),
            .init(heading: String(localized: "Catégorie, réserve & notes"),
                  body: String(localized: "Dans la fenêtre « Modifier » d'un ingrédient : la catégorie (« Catégorie ») le déplace entre les groupes affichés dans Courses/Inventaire ; le toggle « Réserve (ingrédient de base) » (beurre, sel, huile…) l'affiche comme restant dans l'onglet Restes sans jamais compter comme un « plat de restes » ; un champ « Notes » garde un rappel personnel (marque préférée, toujours prendre du bio…), visible sur la fiche de l'ingrédient.")),
            .init(heading: String(localized: "Personnaliser un ingrédient (icône & photo)"),
                  body: String(localized: "En touchant un ingrédient puis « Modifier », vous pouvez lui donner une icône (un emoji ou une icône Apple) et une photo facultative — pratique pour représenter la marque ou l'emballage que vous achetez d'habitude. Cochez « Utiliser la photo comme icône » pour afficher directement la photo comme vignette dans vos listes. Sur la fiche de consultation, touchez la photo pour l'agrandir et zoomer. La photo se remplace ou se supprime à tout moment. Icônes et photos restent sur votre appareil (elles ne sont pas incluses dans les fichiers partagés).")),
            .init(heading: String(localized: "Ajustement personnel du stock"),
                  body: String(localized: "Sur la fiche d'un ingrédient (Courses ou Inventaire), le bouton « Ajouter un ajustement personnel » permet de corriger le stock estimé pour un événement ponctuel non planifié — ex. « j'ai acheté 40 g de plus » ou « j'ai mangé une baguette de plus que prévu » (quantité négative). Chaque événement s'additionne aux précédents de la semaine (un petit historique liste tout, avec suppression possible d'un événement précis). Cet ajustement se combine avec ce que les courses de la semaine ajoutent déjà (surplus de conditionnement, ajouts manuels) : la somme s'affiche en vert (ajout) ou rouge (retrait) dans la liste, et la fiche détaillée sépare les deux portions. Remis à zéro chaque semaine.")),
            .init(heading: String(localized: "Cuisiner avec mon frigo"),
                  body: String(localized: "Onglet Restes → « Cuisiner avec mon frigo » : l'app propose les recettes existantes dont vous possédez au moins un certain pourcentage des ingrédients (seuil réglable, 50 % par défaut ; les basiques comme sel et beurre ne comptent pas). Chaque suggestion affiche la couverture et ce qu'il manque ; touchez-la pour ouvrir la recette. Glissez une suggestion vers la gauche pour ajouter directement le manquant à la liste de courses (onglet Courses → section « Ajouts manuels », que vous pouvez vider ou envoyer vers Rappels).")),
            .init(heading: String(localized: "En dessous du seuil"),
                  body: String(localized: "Si aucune recette n'atteint le seuil, utilisez le prompt « idée recette » pour demander à un LLM externe une idée à partir de vos restes.")),
        ])

    static let importExport = TutorialArticle(
        title: String(localized: "Partager, importer, sauvegarder"),
        systemImage: "arrow.up.arrow.down.circle",
        shortTitle: String(localized: "Partager"),
        summary: String(localized: "Partage natif (AirDrop, Messages, Mail), formats JustCuisine & PDF, import guidé."),
        sections: [
            .init(heading: String(localized: "Partager une recette"),
                  body: String(localized: "Depuis la fiche d'une recette, touchez le bouton Partager : la feuille de partage iOS s'ouvre (AirDrop, Messages, Mail, etc.). Deux formats : « JustCuisine » (fichier .justcuisine, réimportable par un autre utilisateur de l'app) et « PDF » (fiche propre, lisible et imprimable, pour ceux qui n'ont pas l'app).")),
            .init(heading: String(localized: "Partager plusieurs recettes"),
                  body: String(localized: "Onglet Recettes → menu « … » → « Sélectionner » (ou appui long sur une recette → « Sélectionner »). Cochez les recettes voulues, puis touchez Partager et choisissez le format. Vous pouvez aussi partager d'un coup toutes les recettes du filtre/tag courant via le menu « … ».")),
            .init(heading: String(localized: "Recevoir des recettes"),
                  body: String(localized: "Ouvrez le fichier .justcuisine reçu (AirDrop, Messages, Mail, Fichiers) : JustCuisine s'ouvre et importe. Une seule recette est ajoutée automatiquement. Pour plusieurs, un écran de sélection s'affiche : toutes cochées par défaut, vous pouvez en décocher, ouvrir la fiche complète d'une recette avant de décider, puis confirmer.")),
            .init(heading: String(localized: "Tags automatiques & doublons"),
                  body: String(localized: "Les recettes importées reçoivent le tag système « Ajout récent » (et « Non noté » tant qu'elles n'ont pas de note). Si une recette du même nom existe déjà, l'app N'ÉCRASE JAMAIS : elle importe la nouvelle avec « (importé) » à la fin du titre et vous prévient. Vous restez libre de la renommer ou de la supprimer.")),
            .init(heading: String(localized: "Avancé : JSON & prompts"),
                  body: String(localized: "Réglages → Import / Export → « Avancé (JSON & prompts) » : consultez et copiez la structure JSON complète d'une recette, et générez un prompt LLM à partir de quelques indications (type de plat, cuisine, contraintes, ingrédients imposés…). Le prompt intègre la structure attendue et toutes les consignes (étapes détaillées, explications « Pourquoi ? ») pour obtenir une recette directement importable.")),
            .init(heading: String(localized: "Sauvegarde complète (changer d'appareil)"),
                  body: String(localized: "Réglages → Import / Export : « Exporter tout » enregistre l'intégralité de vos données (recettes, planning, préférences) en .json via Fichiers. « Restaurer une sauvegarde » REMPLACE toute la base à partir d'un fichier (confirmation demandée). Idéal pour migrer d'appareil, 100 % local. Les médias (photos/vidéos) sont référencés, pas inclus dans le JSON.")),
        ])

    static let raccourcis = TutorialArticle(
        title: String(localized: "Raccourcis, Siri & automatisations"),
        systemImage: "square.stack.3d.up",
        shortTitle: String(localized: "Raccourcis"),
        summary: String(localized: "Piloter presque toute l'app depuis Raccourcis et Siri."),
        sections: [
            .init(heading: String(localized: "Un pilier de l'app"),
                  body: String(localized: "JustCuisine expose un large jeu d'actions à l'app Raccourcis et à Siri (recherchez « JustCuisine »). Deux familles : consulter vos données et modifier votre base. Vous pouvez ainsi automatiser presque tout, sans ouvrir l'app à chaque fois.")),
            .init(heading: String(localized: "Consulter (lecture)"),
                  body: String(localized: "Repas du jour, Consulter les restes, Jour des restes, Afficher / Exporter la liste de courses, Consulter l'inventaire, Lister les recettes (toutes / favorites / archivées / de base), Mes réglages, Mon équipement, Copier le prompt des restes. Ces actions renvoient un texte réutilisable dans vos raccourcis (envoi par message, note, etc.).")),
            .init(heading: String(localized: "Créer & modifier (écriture)"),
                  body: String(localized: "Créer une recette (sans JSON : titre, ingrédients « Nom, quantité, unité », temps, tags, note, remarques, lien vidéo), Modifier une recette (toutes ses propriétés), Supprimer / Archiver / Restaurer une recette, Supprimer les recettes de base, Marquer favorite, Ajouter / Retirer un ingrédient, Définir un stock d'inventaire, Définir le prix d'un ingrédient. Les recettes et ingrédients sont désignés par leur nom.")),
            .init(heading: String(localized: "Créer une recette depuis un lien / une IA"),
                  body: String(localized: "« Ajouter une recette depuis un lien » crée une recette minimale (titre + lien vidéo). « Importer une recette (JSON) » accepte une recette en JSON JustCuisine (ingrédients par nom) — idéal pour un raccourci qui envoie un lien à une IA, récupère la recette déduite et l'importe. Chaque étape peut être une simple chaîne ou un objet avec des explications pédagogiques facultatives (why, science, successSigns, commonMistakes, tips, variants, substitutions) : c'est ainsi qu'un raccourci peut créer des recettes déjà enrichies du « Pourquoi ? ». Unités reconnues : g, kg, ml, l, piece, tbsp, tsp. Les ingrédients inconnus sont créés automatiquement. Placées dans un raccourci, ces actions apparaissent aussi dans la feuille de partage (YouTube, Instagram → Partager → votre raccourci).")),
            .init(heading: String(localized: "Exemple d'automatisation complète"),
                  body: String(localized: "Enchaînez : Copier le prompt des restes → l'envoyer à votre IA (action de l'app IA) → passer sa réponse à « Importer une recette (JSON) ». La nouvelle recette adaptée à vos restes est créée automatiquement. Autre exemple : « Consulter l'inventaire » → générer un prompt via l'IA → « Importer une recette (JSON) » → « Marquer favorite ».")),
            .init(heading: String(localized: "Bon à savoir"),
                  body: String(localized: "Les actions de modification déposent une demande appliquée à la prochaine ouverture (ou retour au premier plan) de l'app : ouvrez JustCuisine pour finaliser. Elles n'altèrent jamais le menu de la semaine en cours ; seules les données (recettes, ingrédients, inventaire) sont mises à jour, et les courses/budget sont recalculés en conséquence.")),
        ])
}
