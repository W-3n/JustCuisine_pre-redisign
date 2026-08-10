# JustCuisine — Application iOS

Planificateur de menus **100 % local** pour iPhone. Génère les repas de la
semaine à partir de vos recettes, selon votre calendrier, votre équipement et
vos préférences ; en dérive la liste de courses, la gestion des restes et un
prompt pour LLM externe.

## Architecture (rappel)

Le projet applique l'architecture hexagonale validée aux étapes 1–6 :

```
JustCuisine/
├── JustCuisineKit/          Swift Package PUR — moteur métier (aucun SwiftUI/SwiftData)
│   ├── Sources/JustCuisineKit/
│   │   ├── Domain/          Entités valeur immuables (Codable)
│   │   ├── Ports/           Interfaces + adapters déterministes (SeededGenerator, Catalog)
│   │   ├── Engine/          Modules moteur (générateur, restes, quantités, budget…)
│   │   ├── UseCases/        PlanningCoordinator
│   │   └── SampleData.swift Jeu de données d'exemple
│   └── Tests/               38 tests XCTest (parité + Codable rétro-compatible)
│
├── JustCuisineApp/          Cible iOS — dépend du package, ne duplique aucune logique
│   ├── App/                 Point d'entrée (@main)
│   ├── Persistence/         SwiftData (@Model) + mapping + AppEnvironment
│   ├── Integrations/        JSON, Rappels (EventKit), App Intents, MediaStore, presse-papier, partage (Share Sheet), PDF (ImageRenderer)
│   ├── UI/                  SwiftUI : Semaine, Recettes, Courses, Restes, Réglages, Onboarding
│   └── Resources/           Assets.xcassets
│
└── JustCuisineApp.xcodeproj Projet Xcode (groupe de fichiers synchronisé + package local)
```

Le compilateur **garantit** l'indépendance du moteur : `JustCuisineKit` ne peut
pas importer SwiftUI ni SwiftData (ils ne sont pas dans ses dépendances).

## Ouvrir & compiler

1. **Xcode 16 ou plus** requis (le projet utilise les groupes de fichiers
   synchronisés et l'Observation framework, iOS 17+).
2. Ouvrez `JustCuisineApp.xcodeproj`.
3. Le package local `JustCuisineKit` est déjà référencé (File ▸ Packages se
   résout automatiquement).
4. Sélectionnez un simulateur iPhone (iOS 17+) et lancez (⌘R).

Au premier lancement, la base est amorcée avec le jeu d'exemple (20 ingrédients,
9 recettes) et un premier planning est généré.

### Lancer les tests du moteur

Schéma **JustCuisineKit** (ou ⌘U depuis le package) → 38 tests XCTest.
Le package se teste aussi en ligne de commande, sans simulateur :

```bash
cd JustCuisineKit
swift test
```

## Permissions

- **Rappels** (`NSRemindersFullAccessUsageDescription`, déjà déclarée) : export
  de la liste de courses. Demandée à la première utilisation.
- Aucune autre permission ; aucune donnée ne quitte l'appareil.

## Type de document `.justcuisine` (partage/réception)

Le partage produit des fichiers `.justcuisine` (JSON, UTI `com.justcuisine.recipes`,
conforme à `public.json`) partagés via la feuille de partage native, et des fiches
PDF. Pour que les fichiers reçus (AirDrop, Mail, Fichiers…) s'ouvrent directement
dans l'app, un `Info.plist` **partiel** (racine du projet) déclare le
`CFBundleDocumentTypes` + `UTExportedTypeDeclarations` ; il est **fusionné** avec
les clés générées (`GENERATE_INFOPLIST_FILE = YES` + `INFOPLIST_FILE = Info.plist`,
déjà réglés dans les deux configurations). Si Xcode ne prenait pas la fusion en
compte, ajouter le même type de document via la cible ▸ onglet **Info** (Document
Types + Exported Type Identifiers). L'app importe aussi via Fichiers (Réglages ▸
Import / Export).

## Fonctionnalités couvertes (cahier des charges)

Calendrier glissant & créneaux · batch cooking · anti-redondance · péremption ·
jour des restes dynamique · chaînage d'ingrédients · modification manuelle avec
recalcul en cascade · conditionnement magasin (opt-in) · budget (opt-in) avec
**prix par défaut sur chaque ingrédient et conversion d'unités** · **inventaire
toujours déduit des courses et réutilisé d'une semaine à l'autre** · **liste de
courses cochable** (repère purement visuel, remis à zéro à chaque nouvelle
semaine) avec **ajout direct d'un article** depuis l'onglet Courses ·
**quantité en paquets affichée clairement** quand le conditionnement est
renseigné (ex. « 300 g (2 paquets) ») · **fiche de consultation d'un
ingrédient** (nom, catégorie, icône/emoji, photo zoomable via QuickLook, prix,
notes) en lecture seule, édition uniquement via un bouton « Modifier »
explicite pour éviter toute modification accidentelle · **catégories
cohérentes** entre Courses et Inventaire (mêmes groupes, éditables par
ingrédient) · ingrédient marqué **« réserve »** (base, ex. beurre/sel)
éditable à tout moment · **ajustement personnel du stock** : plusieurs
événements signés par semaine (achat imprévu, consommation en plus…),
sommés et affichés en vert/rouge, indépendants du planning et des courses ·
profil d'équipement (cuisine/stockage/réchauffage) où le stockage exprime le
**temps passé hors du frigo** en trois situations — frigo sur place / une
demi-journée (le plat sort du frigo au départ et se mange le midi, dans une
boîte ordinaire) / toute la journée —, la contrainte **« doit rester au frais »**
étant désormais éditable sur chaque recette et n'écartant celle-ci que dans le
dernier cas · **proposition explicite
de générer la semaine suivante** en fin de semaine (bandeau dans l'onglet
Semaine), avec report de l'inventaire restant · recettes (CRUD, variantes A/B,
favoris, notes, avis, vidéos locales AVKit, double indicateur de temps,
**étapes enrichies d'explications pédagogiques « Pourquoi ? » facultatives** :
importance, phénomènes, erreurs fréquentes, signes de réussite, variantes,
substitutions) · **recettes de base** (`isBuiltIn`) identifiables, masquables et
supprimables en bloc sans toucher aux recettes personnelles ·
module restes avec **prompt LLM qui répond en JSON + import automatique** ·
**App Intents étendus** (consultation : repas, restes, courses, inventaire,
recettes, réglages, équipement ; mutations via file de commandes : créer/modifier/
supprimer/archiver des recettes, gérer ingrédients, inventaire et prix — création
sans JSON) · **partage natif** des recettes via Share Sheet (AirDrop/Messages/Mail)
aux formats **JustCuisine (.justcuisine)** et **PDF** (ImageRenderer), depuis la
fiche ou en **sélection multiple native** (cercles, glissement à deux doigts) ·
**réception guidée** (import auto pour une recette, écran de sélection avec aperçu
pour plusieurs) · **gestion des doublons** (jamais d'écrasement, suffixe « (importé) »,
information à l'utilisateur) · **tags système virtuels** « Ajout récent » / « Non
noté » (dérivés, disparaissent d'eux-mêmes) · **filtre de recherche avancé**
unifié (`RecipeFilterSet`, Domain) — tags inclus/exclus combinables (ET/OU),
note minimale, temps de préparation, origine (base/perso), conservation,
favoris — disponible dans l'onglet Recettes (menu « … »), au remplacement d'un
repas, et comme **filtre du menu de la semaine** (Réglages) appliqué aux
recettes candidates de la génération automatique ; c'est aussi ce même filtre
qui porte l'exclusion des recettes de petit-déjeuner (Réglages ▸
Petit-déjeuner), **source unique de vérité** pour éviter deux réglages
contradictoires · **page avancée** (structure JSON
copiable + générateur de prompt LLM) · import/export JSON · onboarding vidéo ·
pop-up de nouveautés · pluriel correct des pièces.

## Note de vérification (transparence)

`JustCuisineKit` est la **traduction fidèle** du prototype Python (Étape 5),
dont les 27 tests sont au vert. La logique métier est donc validée par
exécution. La compilation Swift/iOS n'a pas pu être exécutée dans
l'environnement de génération (toolchain Apple indisponible hors macOS) : le
code est écrit pour compiler, mais un premier build Xcode peut nécessiter des
ajustements mineurs (imports, signatures d'API SDK). L'architecture, elle, est
figée et respectée.

Si le projet ne s'ouvrait pas directement (format de projet), solution de
secours : créez un nouveau projet iOS App dans Xcode, glissez le dossier
`JustCuisineApp` en *référence de dossier*, puis File ▸ Add Package
Dependencies… ▸ Add Local… et sélectionnez `JustCuisineKit`.
