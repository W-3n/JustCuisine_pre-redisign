# Audit performances — JustCuisine

Lecture du code SwiftUI/SwiftData de `JustCuisineApp`. Quatre causes concrètes ressortent, toutes indépendantes du modèle d'iPhone : elles viennent de travail refait inutilement sur le thread principal. Sur un 16 Pro Max ça se voit comme un petit à-coup ; sur un iPhone 11 le même code coûte 3 à 4 fois plus cher en CPU, d'où le freeze.

## 1. Le catalogue est reconstruit à chaque accès (cause principale des ouvertures de fiches lentes)

Dans `AppEnvironment.swift` (ligne 176) :

```swift
var catalog: InMemoryCatalog { InMemoryCatalog(ingredients: ingredients, recipes: recipes) }
```

`catalog` est une propriété calculée, pas stockée. Chaque lecture reconstruit entièrement `InMemoryCatalog` (`Catalog.swift`), c'est-à-dire quatre dictionnaires bâtis en itérant sur TOUS les ingrédients et TOUTES les recettes/variantes. Or ce catalogue est relu à l'intérieur de fonctions appelées PAR LIGNE dans les listes : `weeklyConsumption`, `weeklyAddition`, `inventoryWeeklyDelta`, `personalAdjustment`, `combinedWeeklyAddition` (toutes dans `AppEnvironment.swift`, lignes 337-579) l'appellent chacune au moins une fois.

Le cas le plus flagrant : `IngredientsView.row(_:)` dans `InventoryView.swift` (lignes 94-130), qui s'exécute une fois par ingrédient affiché dans l'onglet Inventaire, appelle `env.inventoryWeeklyDelta` puis `env.combinedWeeklyAddition` — soit 4 à 5 reconstructions complètes du catalogue par ligne. Pour une liste de 150 ingrédients, ouvrir l'onglet Inventaire reconstruit le catalogue plusieurs centaines de fois pour un seul affichage. Même chose dans `IngredientDetailSheet.swift` (lignes 116-146, la fiche qui s'ouvre en touchant un ingrédient) : cinq appels différents à des fonctions qui repassent chacune par `catalog`, donc la fiche recalcule tout avant même de s'afficher — c'est exactement le symptôme décrit (« ouverture des fenêtres ingrédient » lente).

Correctif : transformer `catalog` en propriété stockée, reconstruite uniquement dans `rebuildCoordinator()` (déjà appelée à chaque mutation du référentiel) au lieu d'à chaque lecture. C'est un changement d'une ligne avec un gain potentiellement énorme, puisque toutes les fonctions listées ci-dessus en dépendent.

## 2. Les photos sont décodées en pleine résolution à chaque ligne de liste

`RecipeThumbnail.swift` (lignes 17-26) et `IngredientIconView.swift` (lignes 17-26) font toutes les deux :

```swift
UIImage(contentsOfFile: url.path)
```

directement dans le `body`, pour afficher une vignette de 26 à 44 points. Aucun redimensionnement à l'import : `MediaStore.importImage(data:)` (`MediaStore.swift`, ligne 29) écrit sur disque exactement les données reçues du sélecteur de photos, donc potentiellement une photo de 12 Mpx (souvent 3 à 8 Mo). Chaque fois qu'une ligne contenant une photo doit se redessiner (ouverture d'écran, scroll, changement d'onglet, ou même simplement la recherche qui filtre la liste), iOS redécode l'image entière en mémoire avant de la réduire à l'affichage. Aucun cache n'intervient entre les deux.

C'est probablement la cause principale de la lenteur au changement de page et au clavier : dès qu'une liste contenant des vignettes-photos doit se recalculer (taper une lettre dans la recherche, ouvrir un onglet), le thread principal décode plusieurs images pleine résolution avant de pouvoir répondre à l'interaction suivante — d'où le clavier qui met du temps à apparaître, puisque son animation partage le même thread que ce décodage.

Correctif : downsampler les photos à l'import (ex. `CGImageSourceCreateThumbnailAtIndex` avec `kCGImageSourceThumbnailMaxPixelSize` autour de 300-400 px, largement suffisant pour une vignette) plutôt qu'à l'affichage, et écrire cette version réduite sur disque au lieu de l'original. Un cache mémoire (`NSCache<NSURL, UIImage>`) devant `MediaStore.url(for:)` éliminerait aussi les redécodages répétés du même fichier.

## 3. Le partage PDF de plusieurs recettes bloque le thread principal

Dans `RecipesView.swift`, le bouton « Partager en PDF » de la barre d'outils appelle `shareVisible(.pdf)` → `share(filtered, .pdf)` (lignes 188-206), qui envoie **toutes les recettes actuellement affichées** (potentiellement l'intégralité du référentiel) à `RecipePDFRenderer.makePDF` (`RecipePDF.swift`, lignes 83-105). Cette fonction boucle sur chaque recette et appelle `ImageRenderer.render` de façon synchrone, sur le thread principal (`@MainActor`, pas de `Task` ni `Task.detached`), sans aucun indicateur de progression. Pour un référentiel de plusieurs dizaines de recettes, l'app ne répond plus pendant toute la génération — exactement le freeze décrit lors du partage.

La fiche recette individuelle (`RecipeDetailView.sharePDF`, une seule page) est nettement moins coûteuse et explique pourquoi le problème est surtout visible en partageant depuis la liste plutôt que depuis une recette précise.

Correctif : déplacer la génération PDF hors du thread principal (`Task.detached` + retour au `MainActor` seulement pour présenter le `ShareSheet`), et afficher un indicateur de chargement pendant la génération. À plus long terme, envisager de limiter le partage PDF en masse (avertir au-delà d'un certain nombre de recettes, ou paginer).

## 4. La barre de tags recalcule tout le référentiel à chaque frame

`RecipesView.swift` : `env.allTags` (`EnvPresentation.swift`, lignes 59-61) reparcourt toutes les recettes et calcule leurs tags à chaque lecture. Cette propriété est relue par `tagBar` (le `body` de la barre de tags, réévalué à chaque frappe dans la recherche), par `childSegments` (ligne 237), et par `hasChildren` (ligne 257) — cette dernière étant elle-même appelée une fois par segment affiché dans un `ForEach`. Résultat : afficher N puces de tags recalcule le référentiel complet N+2 fois, à chaque frappe clavier dans la barre de recherche (puisque `search` fait partie du même `body`). C'est un facteur aggravant direct du ressenti « clavier qui traîne » lorsqu'on tape dans Recettes.

Correctif : mémoriser `allTags` dans `AppEnvironment` (recalcul uniquement après `saveRecipe`/`deleteRecipe`, comme `catalog`) plutôt que d'en faire une propriété calculée relue à volonté.

## Priorisation

Le point 1 (catalogue reconstruit à chaque accès) est le plus rentable : correctif d'une ligne, impact sur presque tous les écrans qui listent des ingrédients (Inventaire, fiches ingrédient, ajustements personnels). À traiter en premier.

Le point 2 (photos non redimensionnées) est probablement la cause la plus visible au quotidien (changement de page, clavier) dès que l'utilisateur a ajouté des photos à ses ingrédients/recettes — mais demande une petite migration (les photos déjà importées resteront lourdes tant qu'elles ne sont pas ré-importées ou traitées en arrière-plan).

Le point 3 (freeze au partage) est ponctuel mais le plus spectaculaire, et le plus simple à isoler/tester puisqu'il ne touche qu'un seul fichier.

Le point 4 est un gain plus modeste mais gratuit à corriger en même temps que le point 1, avec la même technique.

## Vérification recommandée

Avant de livrer, valider avec l'Instruments d'Xcode (template Time Profiler) sur un référentiel de test avec 100+ recettes/ingrédients et quelques photos importées en pleine résolution : ouvrir l'onglet Inventaire, taper dans la recherche Recettes, et partager en PDF depuis la liste. Comparer le temps CPU du thread principal avant/après le correctif du point 1 seul, qui devrait déjà donner une idée claire du gain.
