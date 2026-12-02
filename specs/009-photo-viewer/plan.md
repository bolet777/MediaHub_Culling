# Implementation Plan: Examiner une photo en grand

**Branch**: `009-photo-viewer` | **Date**: 2026-12-02 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification de `specs/009-photo-viewer/spec.md`

**Statut (2026-12-02)** : **clos le 2026-12-02** (T001 à T033) : implémenté, testé, cinq contrôles manuels réalisés et réussis par l'utilisateur ([verification.md](verification.md)). *Texte d'origine, avant l'implémentation :* préparé, non implémenté. Périmètre **recommandé** à valider avant `/speckit-implement` ; les choix à relire sont en `research.md`, section 13 (**aucun bloquant**).

## Summary

Ouvrir la photo sélectionnée en grand **à la place de la grille**, l'afficher **ajustée** (réduite, annoncée comme telle) ou à **100 %** (un pixel d'image = un pixel physique, depuis la **pleine résolution** seulement), s'y déplacer, trier depuis cette vue (décisions de la 002 inchangées, identifiant capturé au geste), le tout **sans jamais montrer l'image d'une autre photo**, avec une mémoire bornée et des décodages annulés. **Aucune table, aucune écriture de fichier**. La **comparaison** est la slice suivante (cadrée dans `research.md`, section 10).

## Technical Context

**Language/Version**: Swift 5.9, paquet SwiftPM existant, macOS 14

**Primary Dependencies**: aucune nouvelle (ImageIO, AppKit, SwiftUI, GRDB déjà présents)

**Storage**: **aucun** : catalogue inchangé à `v7` ; rien n'est persisté, aucun cache disque nouveau

**Testing**: XCTest ; fixtures d'images **générées** dans un dossier temporaire (`research.md`, section 12) ; catalogues et préférences temporaires ; **stratégie proportionnée** (constitution, principe VI) : tests ciblés pendant le développement, **une** passe complète finale, **six** mutations ciblées au plus (`Matrice de tests`)

**Target Platform**: macOS 14+, application sandboxée

**Project Type**: application macOS native (SwiftUI pour la structure, **AppKit pour le zoom et le clavier**, constitution II)

**Performance Goals**: aucun seuil promis ; la **mesure T004** (temps et mémoire de décodage de 24, 48 et 100 millions de pixels) **précède** l'implémentation de l'US2 ; l'interface reste réactive (aucun décodage sur le thread principal)

**Constraints**: ne **jamais** écrire dans un dossier de photos ni créer un fichier à côté ; ne toucher ni `cull_*` ni `src_*` (hors `setDecision` existant) ; **les points d'entrée existants (`decide`, `selectPhoto(after:)`, `requestGridFocus`, `DecisionShortcut`) gardent leur nom, leur signature et leur comportement** ; disposition inchangée à la taille minimale ; **une pleine résolution vivante au plus** ; aucun texte ne présente un aperçu ou une image réduite comme un contrôle de netteté

**Scale/Scope**: une photo à la fois ; dizaines de milliers de photos en mémoire (celles de la grille) ; images jusqu'au plafond de `research.md`, section 5

## Constitution Check

| Principe | Verdict |
|---|---|
| I. Trier et retrouver avant l'analyse | Passe. Aide **au tri** : voir en grand, vérifier la netteté, décider ; **aucune** analyse ni mesure automatique de netteté. |
| II. Application native et autonome | Passe. AppKit pour le zoom et le clavier, SwiftUI pour la structure ; aucune dépendance. |
| III. Originaux intacts et collections virtuelles | Passe. **Lecture seule** des originaux ; aucun fichier créé ; empreinte du dossier avant / après (SC-005). |
| IV. Catalogue propre et données non confondues | Passe. **Aucune table** ; seules les décisions existantes sont écrites, par `setDecision`, **sur la photo visée**. |
| V. Lectures externes et interface réactive | Passe, sous réserve de T004 : décodages **hors du thread principal**, **annulables** (avec la limite d'ImageIO, dite), **bornés en mémoire**, indicateur de chargement visible. |
| VI. Essais proportionnés sur données temporaires | Passe. Fixtures générées ; chaque test vise un risque listé ; mutations **réservées** à six protections critiques, sur copie jetable ; **essais graphiques et limites non vérifiées dits à part**. |

Aucune violation à justifier. **Écarts avec `docs/` à signaler** : (1) `docs/02-architecture.md` prévoit un aperçu de ~2 048 px ; le code a 1 600 px et la vue agrandie utilise une image **ajustée à la zone** (`research.md`, section 1) ; (2) le document propose l'agrandissement du `NSScrollView` ; la slice l'écarte (il rééchantillonne, section 6). Résolution proposée : les noter dans `docs/` à la clôture si l'utilisateur valide.

Complexité réelle à surveiller :

- **le focus** : deux vues au clavier (grille, vue agrandie), même garde ; piège connu des slices 001 et 002 (premier répondeur, feuille, champ de saisie) ;
- **les résultats tardifs** : image d'une photo précédente publiée par un décodage en retard (génération et identifiant, I1) ;
- **« 100 % » faux** : mauvaise échelle, interpolation, demi-pixel, aperçu agrandi présenté comme 100 % ;
- **la mémoire** : une pleine résolution de 100 Mpx pèse ~400 Mo ; ImageIO n'est pas interruptible ;
- **`MediaHubCullingApp.swift`** (1 788 lignes) : **ne pas l'agrandir** : l'état de la vue agrandie vit dans `ViewerController` ; l'`AppModel` n'ajoute que quelques points d'entrée.

## Project Structure

### Documentation (cette slice)

```text
specs/009-photo-viewer/
├── spec.md                         # histoires, FR-001 à FR-022, SC-001 à SC-009
├── plan.md                         # ce fichier
├── research.md                     # 100 % sur Retina, niveaux d'image, mémoire, comparaison (cadrage), fixtures
├── data-model.md                   # états en mémoire, géométrie pure, invariants (aucune table)
├── contracts/vue-agrandie.md       # gestes, focus, textes, états, mémoire
├── quickstart.md                   # démonstration et cinq contrôles manuels
├── tasks.md                        # T001 à T033
└── checklists/requirements.md
```

### Source Code (prévu)

```text
Sources/CullingMedia/
├── ViewerGeometry.swift            # NOUVEAU, pur : zoom ajusté, taille en points, bornes, point visé
├── ViewerImageLoader.swift         # NOUVEAU : acteur, deux voies (ajustée, pleine résolution), plafond, annulation
└── ImageDecoder.swift              # + lecture de l'en-tête (dimensions, orientation, profondeur) SANS décoder ; + décodage à maxPixel donné

Sources/MediaHubCulling/
├── ViewerController.swift          # NOUVEAU : @MainActor, phases, génération, publication gardée (I1 à I4)
├── ViewerText.swift                # NOUVEAU, pur : textes et libellés d'accessibilité
├── PhotoViewer.swift               # NOUVEAU : coque SwiftUI (barre, indication, bouton Retour)
├── ViewerScrollView.swift          # NOUVEAU : AppKit (NSScrollView sans agrandissement, vue de dessin, clavier, glisser)
├── LibraryWindow.swift             # le centre montre la grille OU la vue agrandie
├── PhotoGrid.swift                 # Espace et double-clic (rappels), rien d'autre
├── DecisionShortcut.swift          # garde étendue : « la vue qui porte le clavier »
└── MediaHubCullingApp.swift        # points d'entrée : ouvrir, fermer, pas suivant/précédent, fermeture forcée ; PAS d'état de rendu

Tests/
├── Support/ViewerFixtures.swift    # NOUVEAU
├── CullingMediaTests/              # ViewerGeometryTests, ViewerDrawingTests, ViewerImageLoaderTests, ViewerDecodeMeasureTests (sur demande), ViewerDemoFixturesTests
└── MediaHubCullingTests/           # ViewerControllerTests, ViewerModelTests, ViewerLayoutTests

Scripts/demo-library.sh             # + --viewer, --viewer-move (disparition, grande)
```

## Conception

### Géométrie et dessin purs (`CullingMedia`)

`ViewerGeometry` (sans AppKit) : `fitZoom`, `displaySizeInPoints`, `percentLabel`, `alignedOrigin`, `clampedOffset`, `offset(forAim:)` ; définitions exactes en `data-model.md`, section 2. Un **dessin pur** (`ViewerDrawing`) trace une `CGImage` dans un `CGContext` à l'échelle `b` avec ou sans interpolation : testable **sur un bitmap**, sans fenêtre.

### Décodage (`ViewerImageLoader`)

Acteur à **deux voies** (ajustée, pleine résolution), calqué sur `PreviewCoordinator` : une demande **annule** la précédente de sa voie, un résultat porte l'**identifiant de photo et la génération**. Avant tout décodage de pleine résolution, une **lecture d'en-tête** (`CGImageSourceCopyPropertiesAtIndex`, sans pixel) donne dimensions, orientation et profondeur : si le **poids** dépasse le plafond (injectable, 100 Mpx par défaut), la réponse est `refused(pixels, limite)` **sans décoder**. Limiteur à 1 pour la pleine résolution. Le décodeur est **injectable** (tests : retards, journal, compteur de décodages vivants).

### Contrôleur (`ViewerController`, `@MainActor`)

Calque de `PreviewController` : `show(photo:library:root:zone:)`, génération, `publish` **gardé** (I1), phases dérivées en `ViewerLevel` (`data-model.md`, section 1), **libération totale** à la fermeture (I4). Il lit la vignette **déjà en mémoire** (`memoryImage`) pour le provisoire, **jamais** le disque pour ce provisoire. Pour une photo indisponible : vignette en cache `allowDecoding: false`, atténuée, **jamais l'original**.

### Interface (`MediaHubCulling`)

`LibraryWindow` montre la grille **ou** `PhotoViewer` au centre ; le panneau de droite, la barre latérale et la vue de portée **ne changent pas**. `ViewerScrollView` (AppKit) : `NSScrollView` **sans agrandissement**, vue de dessin à taille calculée, glisser / défilement / Maj + flèches, Z, double-clic, Échap, Espace, flèches ; `didChangeBackingProperties` recalcule. La **garde** de `DecisionShortcut.Environment` est réutilisée : la vue agrandie fournit « je suis le premier répondeur » à la place de la grille. `AppModel` : `openViewer()`, `closeViewer()`, `stepViewer(±1)` (via `displayedPhotos`, comme `selectPhoto(after:)`), fermeture forcée aux points de changement de vue **déjà existants** (aucune règle de vue modifiée).

### Données de démonstration

`Scripts/demo-library.sh --viewer [dossier]` crée `/tmp/culling-demo-viewer` (fixtures de `research.md`, section 12) ; `--viewer-move <dossier> disparition` supprime **une** image (`a-supprimer.jpg`, **une seule fois**) ; `--viewer-move <dossier> grande` écrit **la** très grande image (108 Mpx plat). Mêmes garde-fous que les démonstrations précédentes.

## Risques

| Risque | Réponse |
|---|---|
| **Image d'une autre photo à l'écran** (résultat tardif) | génération + identifiant sur chaque demande et chaque résultat ; décodeur retardé et journal de publication en test (SC-003) ; **mutation V03** |
| **100 % faux** (échelle, interpolation, demi-pixel, aperçu agrandi) | définition `research.md`, section 2 ; géométrie pure aux facteurs 1, 1,5, 2, 3 ; dessin testé **au pixel près** sur bitmap ; contrôle manuel par capture d'écran ; **mutations V01, V02** |
| **Décision sur la mauvaise photo** | identifiant capturé au geste ; test de touches enchaînées plus vite que l'écriture ; **mutation V04** |
| **Vue qui s'ouvre au mauvais moment** (champ de saisie, feuille) | même garde que la 002 ; tests champ de saisie, feuille, modal, répétition ; **mutation V05** |
| **Mémoire** (100 Mpx ≈ 400 Mo ; ImageIO non interruptible) | plafond **avant** décodage, une pleine résolution vivante, limiteur à 1, libération vérifiée par référence faible ; mesure T004 ; **mutation V06** ; limite de l'annulation **dite** |
| **Focus perdu** au retour (grille sans clavier) | `requestGridFocus` à la fermeture ; tests du premier répondeur (comme `AppModelFocusTests`) ; contrôle manuel 1 |
| **Régression du clavier de la grille** (Espace, double-clic ajoutés) | tests de caractérisation **avant** de toucher `PhotoGrid` et `DecisionShortcut` (T002) ; aucune assertion existante modifiée (SC-007) |
| **`MediaHubCullingApp.swift` qui grossit** | état de la vue dans `ViewerController` ; seuls quelques points d'entrée dans l'`AppModel` |
| **Écrans à échelle non entière** | limite **déclarée** (`research.md`, section 2), non vérifiée |
| **JPEG tronqué** : comportement d'ImageIO inconnu | **observé** par un test d'exploration puis consigné ; l'interface ne prétend pas que l'image est complète |
| **Fixtures qui ne ressemblent pas à de vraies photos** | déclaré ; aucune bibliothèque réelle n'est regardée |

## Matrice de tests (tout est temporaire)

| Risque | Test (fichier) | Preuve |
|---|---|---|
| Géométrie : zoom ajusté ≤ 1, taille en points, bornes, point visé, `b` ∈ {1 ; 1,5 ; 2 ; 3} | `ViewerGeometryTests` | table de `data-model.md` ; invariants I6, I7 sur jeux fixes **et** aléatoires (graine fixe) |
| Dessin à 100 % pixel pour pixel, sans interpolation, alignement | `ViewerDrawingTests` | bitmap de lignes d'un pixel identique à la source à `b` = 1, 2, 3 |
| Orientations 1 à 8, dimensions annoncées, formats | `ViewerImageLoaderTests` | pixels repères de la fixture après décodage |
| Aperçu embarqué jamais utilisé ; pleine résolution = original | `ViewerImageLoaderTests` | dimensions décodées = dimensions de l'en-tête |
| Plafond avant décodage ; poids 16 bits | `ViewerImageLoaderTests` | plafond **injecté** (1 Mpx) : refus chiffré, **zéro décodage** |
| Annulation, une pleine résolution vivante, libération | `ViewerImageLoaderTests`, `ViewerControllerTests` | compteur du décodeur ; référence faible après fermeture (SC-006) |
| Résultats tardifs | `ViewerControllerTests` | vingt navigations, décodeur retardé dans le désordre, journal de ce qui est **publié** (SC-003) |
| Niveau affiché véridique | `ViewerControllerTests` | « 100 % » seulement pour une image non réduite à z = 1 ; « Chargement… » jamais agrandi |
| Ouverture, fermeture, sélection, focus, garde | `ViewerModelTests` | grille / vue agrandie, feuille, champ de saisie, répétition, fenêtre non principale |
| Navigation : ordre de la grille affichée, extrémités, filtre | `ViewerModelTests` | photos masquées jamais atteintes |
| Fermeture forcée aux changements de vue | `ViewerModelTests` | bibliothèque, période, collection, personne, filtre, sélection vidée |
| Décisions : photo visée, touches enchaînées, avance, erreur d'écriture, photo illisible | `ViewerModelTests` | identifiant capturé (SC-004) ; règles de la 002 |
| Aucune écriture hors `setDecision` ; aucun fichier créé | `ViewerModelTests` | écritures du catalogue comptées ; empreinte du dossier (SC-005) |
| États d'échec : illisible, indisponible, disparue, vide, texte déguisé, tronquée | `ViewerControllerTests` | textes de `contracts/vue-agrandie.md` ; **aucune alerte**, aucune écriture |
| Disposition | `ViewerLayoutTests` | taille minimale avec la vue agrandie, fenêtre hors écran ; **le rendu n'est pas vérifié** |
| Textes | `ViewerControllerTests` (ou `ViewerTextTests`) | aucun mot interdit (« net », « flou », « netteté vérifiée », « HD ») |
| Démonstration | `ViewerDemoFixturesTests` | refus (sans marqueur, non vide, lien symbolique, hors temporaire), une seule application de chaque étape |
| Catalogue inchangé | test de schéma existant | `v1` à `v7` identiques |

**Mutations (six au plus, sur une copie jetable du dépôt, jamais sur le dossier de travail)** : V01 le 100 % ignore le facteur d'échelle ; V02 interpolation active à 100 % ; V03 un résultat d'une génération précédente est accepté ; V04 la décision s'applique à la sélection à l'arrivée du résultat et non à l'identifiant capturé ; V05 l'ouverture ignore la garde (feuille ou champ de saisie) ; V06 le plafond n'est pas appliqué avant décodage. **Restauration garantie** (copie supprimée sans toucher au dossier de travail) et **contrôle d'intégrité** (SHA-256 du dossier de travail avant / après). Les autres comportements sont couverts par des tests **observant le résultat attendu**, sans mutation.

## Ordre de réalisation

1. **Préparation** (T001 à T004) : fixtures, caractérisation **verte sur le code actuel**, démonstration, **mesure** qui tranche le plafond (ou les tuiles).
2. **Fondations** (T005 à T010) : géométrie, dessin, en-tête et décodeur, textes ; tout en pur ou hors fenêtre.
3. **US1** (T011 à T016) : ouvrir, naviguer, fermer. **Essayable seul** (jalon).
4. **US2** (T017 à T020) : 100 %, déplacement, refus de taille.
5. **US3** (T021 à T023) : décisions et avance depuis la vue.
6. **US4** (T024 à T026) : échecs, annulation, libération.
7. **Mutations, documents, passe complète, copie isolée** (T027 à T031).
8. **Point d'arrêt** (T032) : checklist à l'utilisateur ; essais manuels ; clôture (T033) seulement après sa validation.

## Complexity Tracking

Aucune violation de la constitution. **Complexités acceptées et justifiées** : (1) une vue AppKit dédiée pour garder le contrôle de l'échelle (l'agrandissement natif fausserait le 100 %) ; (2) un décodage à **deux niveaux** plus un provisoire, nécessaire pour ne pas bloquer l'interface ni montrer un aperçu agrandi comme un contrôle de netteté ; (3) six mutations ciblées plutôt qu'une campagne systématique (principe VI, version 2.2.0).
