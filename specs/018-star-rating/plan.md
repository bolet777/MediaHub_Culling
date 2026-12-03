# Implementation Plan: Notation par étoiles

**Branch**: aucune. Documents sur `main`, non commités. Le commit `6828bb0` (barre latérale) n'est ni modifié, ni annulé, ni poussé. | **Date**: 2026-12-03 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/018-star-rating/spec.md`

**Statut**: préparé. Pas d'implémentation, pas de migration exécutée, pas de test lancé, pas d'application ouverte.

## Summary

La personne donne à une photo une note de 1 à 5, la change ou l'efface. « Sans note » est l'absence de ligne dans une table nouvelle, `cull_rating`, distincte de `cull_decision`. La rangée remplace l'emplacement réservé sous les trois boutons. Les touches produisent `1` à `5` et `0`, sous la garde déjà utilisée pour P, R, X et U. Une note ne fait pas avancer. La vue agrandie note la photo affichée ; la comparaison note le volet actif. Un groupe montre un mélange explicite et peut être annulé une fois, sans écraser un enregistrement plus récent. Rien n'est écrit dans un fichier, et `xmp:Rating` n'est pas lu. Le filtre, la collection intelligente et les étoiles sous les vignettes restent au suivi.

## Technical Context

**Language/Version**: Swift 5.9, SwiftPM, macOS 14.

**Primary Dependencies**: SwiftUI (rangée, textes), AppKit (touches dans la grille et `ViewerCanvas`), GRDB (migration et transaction). Aucune dépendance nouvelle.

**Storage**: catalogue SQLite privé. Migration `v10-cull-rating`, table `cull_rating` seule. `cull_decision` inchangée.

**Testing**: XCTest. Dossiers et catalogues temporaires. Événements remis à la vue, pas au système.

**Stratégie de tests** (constitution, principe VI) : tests ciblés sur la migration, l'indépendance des décisions, l'absence d'écriture dans les fichiers, la garde des touches, la cible vue agrandie / volet actif, la transaction de groupe et l'annulation refusée. Une passe complète et une compilation à la fin de l'implémentation. Deux mutations ciblées sur copie jetable (N01 transaction, N02 décisions et dossier intacts), SHA-256 avant et après. Pas de campagne. Pas de mesure à grande échelle. Attentes asynchrones bornées. L'essai de `quickstart.md` est dit à part.

**Target Platform**: macOS 14+, application sandboxée.

**Project Type**: application de bureau (SwiftPM, trois cibles : `CullingCore`, `CullingMedia`, `MediaHubCulling`).

**Performance Goals**: aucun seuil nouveau. Une note est une ligne ; le groupe suit le chemin synchrone déjà accepté pour les décisions.

**Constraints**: aucune écriture dans un original, un sidecar, un dossier de photos ou `.mediahub/`. Aucune lecture de `xmp:Rating`. Aucun filtre. Aucune règle de collection. La commande d'ouverture reste `./Scripts/run-app.sh`.

**Scale/Scope**: une note par photo ; un geste de groupe sur la sélection déjà possible. Au-delà, non visé.

## Constitution Check

| Principe | Verdict |
|---|---|
| I. Trier et retrouver avant l'analyse | **Conforme** : noter puis décider est un geste visible, sans analyse. |
| II. Application native et autonome | **Conforme** : Swift, SwiftUI et AppKit déjà présents. Aucune dépendance nouvelle. |
| III. Originaux intacts, collections virtuelles | **Conforme** : la note n'écrit aucun fichier. Pas de collection nouvelle. |
| IV. Catalogue propre, données non confondues | **Conforme**, avec un écart d'emplacement consigné : la note est `cull_`, pas `src_` et pas `ai_`. Elle n'est pas importée depuis le fichier et n'écrase ni une décision ni une étoile de fichier. L'étude mettait `stars` dans `cull_decision` ; la table séparée est la résolution proposée (`research.md`, sections 1 et 2). |
| V. Lectures externes, interface réactive | **Conforme** : aucune lecture de fichier ajoutée. L'écriture d'une ligne reste sur le chemin déjà utilisé pour une décision. |
| VI. Essais proportionnés sur données temporaires | **Conforme** : stratégie ci-dessus. Les assertions de liste de tables changent parce que le schéma gagne une table, et ce changement est nommé (`research.md`, section 10). |

Re-contrôle après la conception : **inchangé**. L'écart avec `docs/02-architecture.md` (colonne `stars`, étoiles 0 à 5, note dans « Dans le fichier ») est écrit dans `research.md`, section 2, et au suivi de `specs/README.md`. Il n'est pas traité comme une nouvelle décision d'architecture.

## Project Structure

### Documentation (this feature)

```text
specs/018-star-rating/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/notation.md
├── tasks.md
├── analysis.md
└── checklists/requirements.md
```

`verification.md` n'existe qu'après l'implémentation et l'essai manuel.

### Source Code (prévu)

```text
Sources/CullingCore/PhotoRating.swift          # PhotoRating, RatingChange, PreviousRating
Sources/CullingCore/CatalogRatings.swift       # migration appelée depuis Catalog.swift, lectures, écritures
Sources/CullingCore/Catalog.swift              # une ligne : enregistrer v10-cull-rating
Sources/CullingMedia/GroupRatingSummary.swift  # résumé pur
Sources/MediaHubCulling/DecisionShortcut.swift # caractère 0–5
Sources/MediaHubCulling/DecisionCommandBar.swift
Sources/MediaHubCulling/DecisionPanel.swift    # aide d'avance, rappel des touches
Sources/MediaHubCulling/GroupActionPanel.swift
Sources/MediaHubCulling/RatingText.swift       # phrases du contrat
Sources/MediaHubCulling/MediaHubCullingApp.swift
Sources/MediaHubCulling/PhotoGrid.swift
Sources/MediaHubCulling/ViewerCanvas.swift
Scripts/demo-library.sh                        # --stars
```

Tests prévus : `Tests/CullingCoreTests/RatingCatalogTests.swift`, `Tests/CullingMediaTests/RatingRulesTests.swift`, `Tests/CullingMediaTests/RatingMetadataIsolationTests.swift`, `Tests/CullingMediaTests/RatingDemoFixturesTests.swift`, `Tests/CullingMediaTests/RatingFixtureExportTests.swift`, `Tests/MediaHubCullingTests/RatingShortcutTests.swift`, `Tests/MediaHubCullingTests/RatingModelTests.swift`, `Tests/MediaHubCullingTests/RatingLayoutTests.swift`, `Tests/MediaHubCullingTests/RatingGroupTests.swift`.

Fichiers de tests existants ajustés seulement pour la table nouvelle ou pour l'emplacement qui devient une commande : ceux de `research.md`, section 10.

## Conception

### Catalogue

`PhotoRating.value`, `RatingChange.stars`, `RatingChange.photoID`, `PreviousRating.stars`, `PreviousRating.photoID`, `cull_rating.asset_id`, `cull_rating.stars` et `cull_rating.updated_at` ont leurs contraintes dans `data-model.md`. L'implémentation ne les resserre pas et ne les élargit pas.

`setRating` et `setRatings` vivent dans `CatalogRatings.swift`. L'observation publie les notes des photos encore dans la bibliothèque. `decide` et la découverte ne gagnent aucune écriture dans `cull_rating`.

### Modèle

`ratings: [Int64: PhotoRating]`, rempli par l'observation. `rate` capture la cible avant l'écriture.

Fourche, la même que `decide` : vue agrandie, comparaison, ou moins de deux photos → `selectedPhotoID`. Sinon → `SelectionRules.target` au moment du geste. Jamais `selectPhoto(after:)` dans `rate`.

Une écriture de note réussie appelle le même incrément que `noteSuccessfulDecisionWrite`, afin qu'une note retire l'annulation d'une décision de groupe, et l'inverse. Le souvenir d'annulation distingue les deux. Une note seule n'enregistre pas d'annulation.

Échec : `decisionError` reçoit le texte du contrat. Pas d'alerte. L'affichage attend l'observation.

### Interface

`DecisionCommandBar` reçoit la note uniforme, le booléen de mélange, et deux actions : poser, effacer. Le mélange laisse les étoiles vides et « Sans note » non choisi. `GroupActionPanel` calcule `GroupRatingSummary` à partir du dictionnaire observé et de la cible.

`PhotoGrid.keyDown` et `ViewerCanvas.keyDown` envoient `0`…`5` à `rate` après la garde. Le volet inactif retourne déjà avant.

Le rappel `ShortcutHint` ajoute 1–5 et 0.

### Règles existantes qui restent

P, R, X, U. Avance après les trois décisions, jamais après « Sans décision », jamais en comparaison, jamais pour un groupe. Pastille de la grille. Collections. Indicateurs techniques. Rapprochement : la note est protégée comme une décision, sans nouvelle règle d'identité.

### Données de démonstration

`Scripts/demo-library.sh --stars`, dossier `/tmp/culling-demo-stars`, six JPEG, le dernier avec un `xmp:Rating` de 3 dans le fichier. Export de test derrière `CULLING_EXPORT_STARS`, ignoré sans cette variable. Aucun catalogue réel, aucune application installée.

## Risques

| Risque | Parade |
|---|---|
| Une note réécrit une décision | comparaison d'octets de `cull_decision` avant et après ; mutation N02 |
| Une note écrit un fichier ou importe `xmp:Rating` | empreinte de dossier ; fixture synthétique avec une étoile de fichier et zéro ligne `cull_rating` ; mutation N02 |
| Le groupe écrit à moitié | une transaction ; mutation N01 sur copie jetable |
| L'annulation écrase une note plus récente | `decisionRevision` ; test : un enregistrement entre les deux, puis annulation, zéro écriture |
| La comparaison note l'autre volet | test : cinq notes sur le volet actif, l'autre identique |
| La rangée élargit la fenêtre | test de géométrie à 1 020 × 640, comme les dispositions déjà présentes |
| Les tests de schéma cassent sans qu'on le dise | liste fermée, section 10 de `research.md` |

## Matrice de tests (tout est temporaire)

| Suite | Prouve |
|---|---|
| `RatingCatalogTests` | migration seule, contraintes de `data-model.md`, absence de ligne, non-réécriture, indépendance de `cull_decision`, transaction, aller-retour d'annulation, photo absente, deux bibliothèques, catalogue déjà migré jusqu'à v9 |
| `RatingRulesTests` | résumé uniforme et mixte, phrase exacte, ordre des comptes |
| `RatingMetadataIsolationTests` | découverte et lecture de mots-clés sur un JPEG synthétique qui porte `xmp:Rating` : aucune ligne de note, dossier inchangé |
| `RatingShortcutTests` | caractères `0`–`5`, `&` ignoré, garde complète, champ de saisie, vue agrandie, volet actif et volet inactif |
| `RatingModelTests` | poser, changer, effacer, décision intacte, pas d'avance même si la case est cochée, avance ensuite sur P, échec sans changement affiché, relance, vingt photos |
| `RatingLayoutTests` | ordre sous les trois boutons, au-dessus de « Sans décision », taille minimale, texte long, mélange sur deux lignes sans élargir |
| `RatingGroupTests` | cible fixée, mélange, effacement partiel, annulation, annulation refusée après une décision ou une note, une photo sans bouton Annuler |
| `RatingDemoFixturesTests` | le script et l'export refusent avant d'écrire ; six fichiers ; un seul porte l'étoile de fichier |
| `RatingRelocationTests` | renommage reconnu, candidat déjà noté non fusionné, note trop ancienne mise à part, choix avant deux notes différentes, notes égales, restitution, refus si une note a changé depuis |
| Ajustements de schéma | uniquement la table et l'identifiant `v10-cull-rating` |
| `DecisionPresentationTests` | l'ordre géométrique reste ; les assertions « réservé » et « pas un bouton » suivent la règle nouvelle |

Les tests existants de décision, de collection, de mot-clé et de technique ne sont pas assouplis. Une assertion change seulement dans les fichiers nommés, pour la raison nommée.

## Ordre de réalisation

1. Migration, type et écriture d'une photo, avec les tests de catalogue.
2. Ajustement nommé des inventaires de tables.
3. Résumé pur et caractère de touche.
4. Rangée d'une photo, modèle, garde, rappel. Tant que le groupe n'est pas là, la rangée du panneau de groupe reste inactive : elle ne note pas la seule photo principale.
5. Persistance, isolation des métadonnées, relance.
6. Vue agrandie et comparaison, par des tests de cible. Pas une seconde rangée.
7. Groupe, textes, transaction, annulation protégée.
8. Démonstration, deux mutations sur copie jetable, ligne dans `tests/README.md`, une passe complète, une compilation.
9. Arrêt. `quickstart.md` est pour la personne. Pas de commit avant sa validation.

Point de coupe possible après l'étape 5 : une photo se note, se retrouve, et n'écrit aucun fichier. Le groupe est l'étape 7.

## Complexity Tracking

| Écart | Pourquoi il reste | Pourquoi une solution plus simple est refusée |
|---|---|---|
| Table `cull_rating` au lieu de la colonne `stars` de l'étude | Le drapeau de `cull_decision` ne peut pas être vide ; « pas de ligne » signifie « Sans décision ». Noter sans décider doit rester possible | Rendre le drapeau nullable changerait la slice 002 et ses tests pour ranger un second geste |
| Pas de `lib_id` / `rel_path` sur la note | Ces colonnes obligeraient à suivre chaque mise à jour de contexte du rapprochement | Les copier sans les maintenir les rendrait fausses après un renommage déjà reconnu |
| Note portée dans le rapprochement existant | Sans cela, une note resterait sur un identifiant écarté et deviendrait inaccessible | Inventer une nouvelle règle d'identité, ou laisser l'orphelin. Le chemin reprend celui de `cull_decision` : choix explicite, journal, restitution, refus si un enregistrement plus récent rend le retour conflictuel |
