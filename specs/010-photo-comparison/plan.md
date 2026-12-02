# Implementation Plan: Comparer deux prises

**Branch**: `010-photo-comparison` | **Date**: 2026-12-02 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification de `specs/010-photo-comparison/spec.md`

**Statut (2026-12-02)** : **clos le 2026-12-02 : tests automatiques, cinq contrôles manuels de l'utilisateur réussis (distincts des tests), commit local** ([verification](verification.md) ; écarts avec ce plan : § 5 de ce document). Périmètre validé par l'utilisateur avant `/speckit-implement` ; les choix à relire sont en `research.md`, section 10 (**aucun bloquant**) ; **un point de décision** conditionne l'US2 : la mesure T004 (`research.md`, section 3).

## Summary

Choisir **explicitement** deux photos (`C`, une marque en mémoire), les afficher **côte à côte** à la place de la grille ou de la vue agrandie, avec une **photo active** qui est aussi la photo sélectionnée ; examiner chaque volet **ajusté** ou à **100 %** et s'y déplacer (le décodage, la géométrie, le dessin et les états de la 009 sont **réutilisés**, un contrôleur par volet) ; décider **sur l'active seulement** (décisions de la 002 inchangées, identifiant capturé au geste) **sans avance automatique** ; **remplacer** une photo par les flèches (en sautant l'autre) ; revenir à la grille avec **l'active sélectionnée et visible**. Le **chargement est borné** : **un seul** décodage de pleine résolution à la fois et un **budget partagé de 100 millions de pixels pondérés** pour les deux, avec **refus chiffré** (jamais d'aperçu agrandi présenté comme du 100 %) ; une photo absente ou illisible n'empêche **pas** l'autre volet. **Aucune table, aucune écriture de fichier.** Le zoom synchronisé est **reporté**.

## Technical Context

**Language/Version**: Swift 5.9, paquet SwiftPM existant, macOS 14

**Primary Dependencies**: aucune nouvelle (ImageIO, AppKit, SwiftUI, GRDB déjà présents)

**Storage**: **aucun** : catalogue inchangé à `v7` ; rien n'est persisté, aucun cache disque nouveau

**Testing**: XCTest ; fixtures **générées** dans un dossier temporaire (`research.md`, section 9) ; décodeurs **injectés** pour la mémoire et les résultats périmés ; catalogues et préférences temporaires ; **stratégie proportionnée** (constitution, principe VI) : tests ciblés pendant le développement, **une** passe complète finale, **quatre** mutations ciblées au plus (`Matrice de tests`)

**Target Platform**: macOS 14+, application sandboxée

**Project Type**: application macOS native (SwiftUI pour la structure, **AppKit pour le dessin et le clavier**, constitution II)

**Performance Goals**: aucun seuil promis ; la **mesure T004** (crête mémoire à deux volets, images ajustées en parallèle, latence d'un remplacement) **précède** l'US2 ; aucun décodage sur le thread principal

**Constraints**: ne **jamais** écrire dans un dossier de photos ni créer un fichier à côté ; ne toucher ni `cull_*` ni `src_*` (hors `setDecision` existant) ; **les points d'entrée existants (`decide`, `selectPhoto(after:)`, `requestGridFocus`, `DecisionShortcut`, `ViewerController`) gardent leur nom, leur signature et leur comportement** hors de la **seule** règle « pas d'avance pendant la comparaison » ; **la vue agrandie seule garde exactement son comportement et ses tests** ; disposition utilisable à la taille minimale ; **un décodage de pleine résolution à la fois** ; budget partagé de 100 Mpx pondérés ; aucun texte ne juge ni ne recommande une photo

**Scale/Scope**: deux photos à la fois ; dizaines de milliers de photos en mémoire (celles de la grille) ; images jusqu'au plafond de la 009

## Constitution Check

| Principe | Verdict |
|---|---|
| I. Trier et retrouver avant l'analyse | Passe. Aide **au tri** : voir deux prises, vérifier le détail, décider ; **aucune** analyse, aucune détection de prises proches, aucun verdict. |
| II. Application native et autonome | Passe. AppKit pour le dessin et le clavier, SwiftUI pour la structure ; aucune dépendance. |
| III. Originaux intacts et collections virtuelles | Passe. **Lecture seule** des originaux ; aucun fichier créé ; empreinte du dossier avant / après (SC-008). |
| IV. Catalogue propre et données non confondues | Passe. **Aucune table** ; seules les décisions existantes sont écrites, par `setDecision`, **sur la photo active** ; la marque n'est jamais une décision ni une collection. |
| V. Lectures externes et interface réactive | Passe, sous réserve de T004 : décodages **hors du thread principal**, **annulables** (limite d'ImageIO dite), **bornés en mémoire** (budget partagé, un décodage à la fois), indicateur de chargement par volet. |
| VI. Essais proportionnés sur données temporaires | Passe. Fixtures générées ; **quatre** mutations réservées à des protections critiques (décision sur la mauvaise photo, avance qui déplace une photo, budget mémoire, résultat d'un autre volet) ; **essais graphiques et limites non vérifiées dits à part**. |

Aucune violation à justifier. **Écart avec `docs/`** : aucun nouveau (`docs/02-architecture.md` prévoit déjà « au centre : grille, vue détaillée ou comparaison ») ; l'écart de la 009 sur l'aperçu de 2 048 px reste noté dans `docs/README.md`.

Complexité réelle à surveiller :

- **la mémoire** : deux pleines résolutions (budget partagé et limiteur commun) ; **non mesurée à deux volets** avant T004 ;
- **la photo active et la sélection** : une seule source de vérité (`selectedPhotoID`) ; tout écart ferait écrire une décision sur la mauvaise photo ;
- **les résultats tardifs** : par volet, avec la session ;
- **le focus** : trois vues au clavier (grille, vue agrandie, volet actif), même garde ;
- **« 100 % » faux** : inchangé depuis la 009 (géométrie et dessin réutilisés) ;
- **`MediaHubCullingApp.swift`** (≈ 1 840 lignes) : **ne pas l'agrandir** : l'état vit dans `CompareController` ; l'`AppModel` n'ajoute que la marque et quelques points d'entrée.

## Project Structure

### Documentation (cette slice)

```text
specs/010-photo-comparison/
├── spec.md                         # quatre histoires, FR-001 à FR-023, SC-001 à SC-011
├── plan.md                         # ce fichier
├── research.md                     # interaction, mémoire (budget, mesure T004), reports, fixtures, choix à relire
├── data-model.md                   # états en mémoire, invariants C1 à C10, règles pures, budget (aucune table)
├── contracts/comparaison.md        # gestes, textes, états, mémoire, disposition
├── quickstart.md                   # démonstration et cinq contrôles manuels
├── tasks.md                        # T001 à T032
└── checklists/requirements.md
```

### Source Code (prévu)

```text
Sources/CullingMedia/
├── ComparePairRules.swift          # NOUVEAU, pur : marque, voisine en sautant l'autre, sélection extérieure
├── ViewerMemoryBudget.swift        # NOUVEAU : acteur de réservations + ressources partagées (limiteur, budget)
└── ViewerImageLoader.swift         # MODIFIÉ : accepte des ressources partagées ; sans elles, comportement de la 009

Sources/MediaHubCulling/
├── CompareController.swift         # NOUVEAU : @MainActor, deux ViewerController, côté actif, session, remplacement
├── CompareText.swift               # NOUVEAU, pur : textes et libellés d'accessibilité
├── PhotoComparison.swift           # NOUVEAU : barre, deux volets (en-tête, cadre, étiquette « Active »), bandeau de marque
├── ViewerCanvas.swift              # MODIFIÉ : volet actif ou non, clic d'activation sans autre effet, Tab, rappels de volet
├── DecisionShortcut.swift          # MODIFIÉ : touches C et Tab, même garde
├── PhotoGrid.swift                 # MODIFIÉ : `C` et Échap (rappels), rien d'autre
├── DecisionPanel.swift             # MODIFIÉ : case d'avance grisée avec explication pendant la comparaison
├── LibraryWindow.swift             # MODIFIÉ : le centre montre grille, vue agrandie OU comparaison ; bandeau de marque
└── MediaHubCullingApp.swift        # points d'entrée : marque, ouvrir, fermer, activer, remplacer ; garde d'avance dans `decide`

Tests/
├── Support/CompareFixtures.swift   # NOUVEAU (réutilise ViewerFixtures)
├── CullingMediaTests/              # ComparePairRulesTests, ViewerMemoryBudgetTests, CompareLoaderTests, CompareMeasureTests (sur demande), CompareDemoFixturesTests, CompareFixtureExportTests
└── MediaHubCullingTests/           # CompareCharacterizationTests, CompareShortcutTests, CompareTextTests, CompareControllerTests, CompareModelTests, CompareLayoutTests, CompareSnapshotTests (sur demande)

Scripts/demo-library.sh             # + --compare, --compare-move (disparition, grandes)
```

## Conception

### Règles pures et budget (`CullingMedia`)

`ComparePairRules` (sans AppKit) : décision de `C`, voisine qui **saute** l'autre photo, règle de sélection extérieure. `ViewerMemoryBudget` (acteur) : réservations par volet, refus chiffré, libération ; `ViewerSharedResources` : le **limiteur** (1) et le **budget**, injectés aux **deux** `ViewerImageLoader`. Sans ressources injectées, le chargeur de la 009 se comporte **à l'identique** (registre à un propriétaire, total = plafond), et **ses tests restent inchangés**.

### Contrôleur (`CompareController`, `@MainActor`)

Possède **deux `ViewerController`** (un par volet, **aucune donnée partagée** hors les ressources communes), le côté actif et la session. `open(left:right:)`, `activate(_ side:)`, `replaceActive(with:)`, `close()` (annule, libère, rend les réservations). Il **fixe** `selectedPhotoID` à chaque activation et remplacement (invariant C2). Il ne connaît **ni** le catalogue **ni** `decide` : la décision reste à `AppModel.decide`, qui lit la sélection **au geste**.

### Interface (`MediaHubCulling`)

`PhotoArea` montre la grille, la vue agrandie **ou** `PhotoComparison`. Chaque volet réutilise `ViewerCanvasView` (dessin 100 % de la 009) ; le volet **actif** reçoit le premier répondeur, l'inactif **transmet** l'activation au premier clic **sans** démarrer de glisser ni de zoom. La garde `DecisionShortcut` est réutilisée ; `C` et Tab s'y ajoutent. **Aucune** touche existante (`P` `R` `X` `U`, Espace, Échap, Z, flèches) ne change de sens hors comparaison.

### Seule modification de règle existante

`AppModel.decide` : `advanceAfterDecision && action != .clear && !isComparing`. La valeur enregistrée de l'option **n'est jamais modifiée** ; la case est grisée par la vue. Test de caractérisation **avant**, test du nouveau comportement **après**.

### Données de démonstration

`Scripts/demo-library.sh --compare [dossier]` crée `/tmp/culling-demo-compare` (fixtures de `research.md`, section 9) ; `--compare-move <dossier> disparition` supprime **une** image (`prise-5-a-supprimer.jpg`, **une seule fois**) ; `--compare-move <dossier> grandes` écrit **les deux** grandes images (48 et 56 Mpx, plates). Mêmes garde-fous que les démonstrations précédentes.

## Risques

| Risque | Réponse |
|---|---|
| **Décision sur la mauvaise photo** (l'inactive) | active = sélectionnée (C2) ; `decide` inchangé ; tests de séquences de gestes avec compteurs d'écritures ; **mutation C01** |
| **Avance automatique qui déplace une photo pendant la comparaison** | garde unique dans `decide` ; test avec l'option activée ; **mutation C02** |
| **Mémoire : deux pleines résolutions simultanées** | budget partagé **avant** décodage, limiteur commun, réservation rendue à la fin réelle ; mesure **T004** ; **mutation C03** |
| **Image d'un autre volet ou d'une autre photo sous un nom** | générations **par volet**, identifiant, session ; résultat périmé présenté **directement** à la publication ; **mutation C04** |
| **Un volet en échec qui bloque l'autre** | contrôleurs, générations et tâches séparés ; test SC-007 |
| **Focus perdu** (volet, grille) | `requestGridFocus` à la sortie ; premier répondeur testé comme `AppModelFocusTests` ; contrôle manuel |
| **Régression de la grille et de la vue agrandie** (nouveau `C`, Échap, sorties) | tests de caractérisation **avant** de toucher `PhotoGrid`, `DecisionShortcut`, `decide` ; aucune assertion existante affaiblie (SC-009) |
| **Sélection extérieure divergente** | règle pure testée (`afterExternalSelection`) |
| **Volets trop étroits** | déclaré (≈ 215 points au minimum) ; test de disposition ; essai manuel |
| **`MediaHubCullingApp.swift` qui grossit** | état dans `CompareController` ; seuls la marque et quelques points d'entrée dans l'`AppModel` |
| **Écrans à échelle non entière, couleur, VoiceOver, plein écran** | limites **déclarées**, non vérifiées |
| **Fixtures qui ne ressemblent pas à de vraies prises** | déclaré ; aucune bibliothèque réelle n'est regardée |

## Matrice de tests (tout est temporaire)

| Risque | Test (fichier) | Preuve |
|---|---|---|
| Marque, ouverture, retrait ; voisine qui saute l'autre ; sélection extérieure | `ComparePairRulesTests` | table de `data-model.md`, section 2 ; extrémités ; photo absente de la grille |
| Budget partagé : refus chiffré, remplacement de la réservation, libération, annulée avant / pendant | `ViewerMemoryBudgetTests` | acteur pur, aucun décodage |
| Un seul décodage à la fois, budget respecté, rien décodé si refusé | `CompareLoaderTests` | décodeurs injectés avec compteur de concurrence ; budget réduit (1 Mpx) ; 009 inchangée |
| Garde, `C`, Tab, Échap, Espace, aucune touche existante changée | `CompareShortcutTests` | mêmes cas que `ViewerShortcutTests` |
| Textes, mots interdits, arrondis | `CompareTextTests` | libellés de `contracts/comparaison.md` |
| Indépendance des volets ; résultats périmés par volet ; échec d'un volet ; libération | `CompareControllerTests` | décodeur retardé dans le désordre ; journal de publication ; présentation **directe** de résultats périmés ; références faibles ; registre vide |
| Marque, ouverture depuis la grille et la vue agrandie, active = sélectionnée, sortie, fermetures forcées, garde | `CompareModelTests` | vraie `LibraryWindow` hors écran, comme `ViewerModelTests` |
| Décisions **sur l'active seulement**, touches enchaînées, **aucune avance**, option inchangée, flèches qui remplacent en sautant | `CompareModelTests` | compteurs d'écritures du catalogue ; décisions des deux photos relues ; empreinte du dossier |
| Disposition à la taille minimale, volet étroit, nom long | `CompareLayoutTests` | fenêtre hors écran ; **le rendu n'est pas vérifié** |
| Démonstration | `CompareDemoFixturesTests` | refus (sans marqueur, non vide, lien symbolique, hors temporaire), une seule application de chaque étape |
| Mémoire réelle à deux volets | `CompareMeasureTests` (sur demande) | **mesure**, jamais assertée (T004) |
| 009 inchangée | suites existantes | vert **sans changement d'assertion** |
| Catalogue inchangé | test de schéma existant | `v1` à `v7` identiques |

**Mutations (quatre au plus, sur une copie jetable du dépôt, jamais sur le dossier de travail)** : **C01** la sélection ne suit pas l'activation (la décision part sur la photo restée sélectionnée, c'est-à-dire l'inactive) ; **C02** l'avance automatique n'est pas supprimée pendant la comparaison ; **C03** le budget partagé n'est pas appliqué (les deux pleines résolutions dépassent le total) ; **C04** un résultat d'un autre volet ou d'une génération précédente est accepté. **Restauration garantie** (copie jetable, jamais le dossier de travail), contrôle d'intégrité (SHA-256 avant / après). Une mutation qui survit reçoit **un test**. **Aucune autre mutation** sans l'accord de l'utilisateur. Justification : les trois premières écrivent ou chargent **la mauvaise chose sans que rien ne le signale** ; le reste est couvert par des assertions précises.

## Ordre de réalisation

1. **Préparation** (T001 à T004) : fixtures, caractérisation **verte sur le code actuel**, démonstration, **mesure** qui tranche le budget.
2. **Fondations** (T005 à T010) : règles pures, budget, chargeur à ressources partagées, textes ; tout hors fenêtre.
3. **US1** (T011 à T016) : marquer, ouvrir, sortir. **Essayable seule** (jalon).
4. **US2** (T017 à T019) : 100 % par volet, activation, déplacement, refus de budget (**après** la décision de T004).
5. **US3** (T020 à T022) : décisions sur l'active, pas d'avance, remplacement.
6. **US4** (T023 à T024) : échecs par volet, résultats périmés, libération.
7. **Mutations, documents, passe complète, copie isolée** (T025 à T029).
8. **Point d'arrêt** (T030) : checklist à l'utilisateur ; clôture (T031, T032) seulement après sa validation.

## Complexity Tracking

Aucune violation de la constitution. **Complexités acceptées et justifiées** : (1) **un contrôleur par volet** plutôt qu'un contrôleur à deux images : l'indépendance (états, générations, échecs) est donnée par construction ; (2) **ressources partagées injectées** (limiteur et budget) plutôt qu'un chargeur unique : la 009 reste identique ; (3) **quatre mutations** ciblées plutôt qu'une campagne systématique (principe VI).
