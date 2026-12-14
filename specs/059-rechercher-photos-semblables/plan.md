# Implementation Plan: Rechercher des photos semblables

**Branch**: `059-rechercher-photos-semblables` (répertoire de spécification ; aucune branche git créée) | **Date**: 2026-12-14 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/059-rechercher-photos-semblables/spec.md`

**Status**: Planification, conception et tâches terminées le 2026-12-14. Aucun code applicatif écrit par ces commandes.

## Summary

Ajouter au menu contextuel d’une vignette une recherche image→image qui fixe la vignette cliquée comme référence, applique la vue et les filtres avant le classement, puis montre jusqu’à 30 autres entrées analysées. Le parcours réutilise l’espace mSigLIP actif, `SemanticSearchCorpus`, `ContentRanking` et `ExactScan`, sans encoder de texte ni créer d’index.

Le calcul pur reçoit les entrées déjà filtrées, retire la référence de cet ensemble, limite le classement à 30 et conserve les règles existantes de service des vecteurs et de couples JPEG+DNG. Une session dédiée dans l’application porte la référence et une génération monotone, assure l’exclusion mutuelle avec la recherche texte, publie la pastille et ignore tout résultat tardif.

## Technical Context

**Language/Version**: Swift 5.9, SwiftPM.

**Primary Dependencies**: SwiftUI et AppKit ; GRDB, Accelerate et le moteur sémantique existant. Aucune nouvelle dépendance.

**Storage**: lecture seule du catalogue privé et du fichier `ai_` existant. Session et résultats en mémoire seulement ; aucune table ni migration.

**Testing**: XCTest, vecteurs synthétiques déterministes, catalogues et dossiers temporaires. Aucun poids de modèle ni bibliothèque personnelle.

**Stratégie de tests** (constitution, principe VI): tests ciblés pendant le développement sur le classement, la session asynchrone, le menu et l’intégration des filtres ; attentes asynchrones bornées ; une passe `./Scripts/test.sh full` et un `swift build` à la fin. Aucune mutation : la péremption et les générations sont couvertes par des assertions déterministes précises. L’essai réel de [quickstart.md](quickstart.md), VoiceOver et les limites non vérifiées restent distingués des tests automatisés.

**Target Platform**: macOS 14+, application sandboxée.

**Project Type**: application de bureau native ; SwiftUI pour la structure, AppKit pour la grille.

**Performance Goals**: classement hors fil principal et interaction de la galerie disponible pendant le calcul. Aucun nouveau seuil de latence produit n’est introduit.

**Constraints**: hors ligne ; espace mSigLIP actif uniquement ; aucun encodeur de texte ; au plus 30 résultats ; aucun score ni seuil de correspondance faible ; aucune analyse implicite ; aucune écriture dans les photos, sidecars ou données métier ; textes fr/en via `L10n`.

**Scale/Scope**: réutilise le plafond existant de 130 000 vecteurs résidents par bibliothèque ; environ 12 fichiers applicatifs modifiés et 12 suites de tests créées ou étendues, 4 contrats de conception.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principe | Verdict avant recherche |
|---|---|
| I. Trier et retrouver avant l’analyse | **Conforme** : résultat visible et essayable ; la fonction aide à retrouver des variantes et ne prend aucune décision. |
| II. Application native et autonome | **Conforme** : SwiftUI/AppKit et moteur déjà intégré ; aucune dépendance vers une autre application. |
| III. Originaux intacts | **Conforme** : lecture seule ; aucune analyse ni écriture déclenchée par la commande. |
| IV. Catalogue propre et données non confondues | **Conforme** : aucun stockage nouveau ; référence et rangs restent une session éphémère. |
| V. Interface réactive | **Conforme** : balayage hors fil principal, annulation et garde de génération ; changement de bibliothèque invalide le travail. |
| VI. Essais proportionnés | **Conforme** : vecteurs synthétiques et données temporaires ; essai photographique court séparé. |
| VII. Textes visibles et localisation | **Conforme** : codes structurés hors application, textes fr/en dans `Localizable.xcstrings` via `L10n`. |

**GATE initial**: passé, sans exception ni amendement constitutionnel.

**Re-contrôle après conception**: passé. [research.md](research.md) réutilise les garanties de la 041/042, [data-model.md](data-model.md) n’ajoute aucune donnée persistante et les [contrats](contracts/) interdisent l’encodeur texte, les écritures et les résultats périmés. Aucun écart à la constitution ni à l’étude n’est introduit.

## Project Structure

### Documentation (this feature)

```text
specs/059-rechercher-photos-semblables/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── tasks.md
├── verification.md
├── checklists/
│   └── requirements.md
└── contracts/
    ├── classement.md
    ├── interface.md
    ├── session.md
    └── validation.md
```

### Source Code (repository root)

```text
Sources/CullingCore/
└── SemanticSearchTypes.swift            # limite 30 et types purs si partagés

Sources/CullingMedia/
└── ContentRanking.swift                 # limite paramétrable ; règles de service inchangées

Sources/MediaHubCulling/
├── SimilarPhotoSearchController.swift   # session, génération, annulation
├── AppModel+SimilarPhotoSearch.swift     # résolution référence, corpus, classement
├── SimilarPhotoSearchText.swift         # point d’accès L10n
├── SimilarPhotoSearchStatusLine.swift   # couverture et disponibilité
├── PhotoGrid.swift                       # menu contextuel et identité cliquée
├── MediaHubCullingApp.swift              # état, filtres, tri et publication
├── FilterBar.swift                       # pastille et ligne d’état
├── LibraryWindow.swift                   # branchement du menu et messages
└── Resources/Localizable.xcstrings       # français et anglais

Tests/CullingMediaTests/
└── SimilarPhotoRankingTests.swift

Tests/MediaHubCullingTests/
├── SimilarPhotoSearchControllerTests.swift
├── SimilarPhotoSearchModelTests.swift
├── SimilarPhotoSearchModeTests.swift
├── SimilarPhotoSearchAvailabilityTests.swift
├── SimilarPhotoSearchConcurrencyTests.swift
├── SimilarPhotoSearchNoTextEncodingTests.swift
├── SimilarPhotoSearchPresentationTests.swift
├── SimilarPhotoSearchLayoutTests.swift
├── PhotoGridContextMenuTests.swift
├── SimilarPhotoSearchTextTests.swift
└── SimilarPhotoSearchNoWriteTests.swift
```

**Structure Decision**: le classement générique reste dans `CullingMedia`, sans texte ni état d’interface. La session, les libellés, le menu AppKit et l’orchestration vivent dans `MediaHubCulling`. Le corpus, l’index, `ExactScan`, `BrowsePublication` et la logique des couples sont réutilisés sans duplication. `FilterCriteria` et les schémas de stockage restent inchangés.

## Implementation Phases

| Phase | Contenu | Preuve attendue |
|---|---|---|
| 1 | Caractériser le classement actuel ; rendre la coupe paramétrable ; filtrer la référence avant appel | V-01 à V-04 |
| 2 | Créer les types et le contrôleur de session image-only, avec génération et annulation | V-05 à V-07 |
| 3 | Résoudre le vecteur servi de la vignette, réutiliser corpus/snapshot, revalider avant publication | V-08 à V-11 |
| 4 | Ajouter le menu contextuel AppKit avec identité cliquée, pastille et état de couverture | V-12 à V-16 |
| 5 | Câbler l’exclusion mutuelle texte/photo, le reranking sur filtre, le tri de session et le changement de bibliothèque | V-17 à V-21 |
| 6 | Localisation, accessibilité, invariance des données et garde-fous contre l’encodeur texte | V-22 à V-25 |
| 7 | Tests ciblés, essai court, passe complète, build et vérification de slice | [quickstart.md](quickstart.md), V-26 |

**Premier incrément utile**: fin de la phase 4, avec menu, classement synthétique, pastille et message de référence absente. La slice n’est toutefois livrable qu’après la phase 5, qui protège les filtres et l’exclusion mutuelle.

## Risk Register

| Risque | Mitigation |
|---|---|
| Lire la sélection au lieu de la vignette cliquée | Capturer `BrowseEntry.identity` depuis l’index de cellule au moment du clic droit ; test avec sélection multiple. |
| Réintroduire la référence ou compter sa propre proximité | Retirer son identité du tableau d’entrées avant `ContentRanking.rank`; tests avec référence dans et hors filtres. |
| Réutiliser par erreur le plafond 200 et le weak-match texte | Limite dédiée 30 ; contrôleur séparé ; aucune dépendance à `ContentWeakMatchPolicy` ou `ContentSearchDisplayWindow`. |
| Deux recherches actives à la fois | Propriété de session de proximité unique et transitions explicites dans [session.md](contracts/session.md). |
| Oublier un usage de `isContentSearchActive` | Introduire un agrégat de session de proximité et auditer tri, chips, sauvegarde de collection, en-tête et grille. |
| Servir un corpus ou une référence périmés | `servedEmbeddingRecord` au départ et avant publication ; `ContentRanking` revalide chaque candidate ; génération monotone. |
| DNG séparé traité comme JPEG | Réutiliser `BrowsePublication` et les règles existantes ; refus si la vignette n’a pas son propre vecteur servi. |
| Textes hors catalogue ou incomplets en anglais | Clés dédiées, point d’accès unique, tests de parité du catalogue et de littéraux. |

## Complexity Tracking

Aucune violation constitutionnelle à justifier.
