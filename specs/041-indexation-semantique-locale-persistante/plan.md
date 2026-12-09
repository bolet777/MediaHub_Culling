# Implementation Plan : Indexation sémantique locale persistante

**Branch** : `041-indexation-semantique-locale-persistante` (répertoire de la spécification ; aucune branche git créée) | **Date** : 2026-12-08 | **Spec** : [spec.md](spec.md)

**Input** : Feature specification from `/specs/041-indexation-semantique-locale-persistante/spec.md`

**Statut** : spécifié le 2026-12-08 ; **implémentation incrémentale en cours** (stockage, indexeur, encodeur mock/Core ML opt-in, `AppModel+SemanticIndexing` / `SemanticIndexingCoordinator` hors MainActor, sans UI recherche). Formats admis en indexation image : **JPEG/PNG** ; DNG/HEIC en réserve explicite. Toujours : pas de commit/push imposés par la slice, pas de modification des scripts `Scripts/`.

## Summary

Cette slice introduit un **fichier SQLite sémantique** (`ai_`) par identité de catalogue, un **pipeline d’indexation** en arrière-plan (lots, annulation, reprise idempotente), le **versionnement complet** de l’espace vectoriel mSigLIP validé en POC, et la **conciliation** avec `src_asset` + empreinte fichier. Pas d’interface de recherche.

L’intégration s’aligne sur `KeywordIndexer` / `Discovery` pour la coexistence avec le scan (012) et les vignettes (031), et sur la slice 039 pour l’unité analysée des couples DNG+JPEG.

## Technical Context

**Language/Version** : Swift 5.9, SwiftPM, macOS 14.

**Primary Dependencies** : GRDB (existant), Core ML, Accelerate, ImageIO (lecture). Pas de nouvelle dépendance SPM pour le stockage.

**Storage** :

- `catalog.sqlite` : migration ajoutant `catalog_instance_id` (UUID).
- `SemanticIndex/<id>.sqlite` : tables `ai_*` ([data-model.md](data-model.md)).

**Testing** : XCTest, `TemporaryLibrary`, catalogues et dossiers temporaires ; encodeur injectable (mock) pour tests sans modèle ; tests d’intégration optionnels avec bundle modèle **local opt-in** hors CI.

**Target Platform** : macOS 14+, sandbox sans réseau pour l’indexation.

**Performance Goals** :

- Ne pas bloquer le MainActor au-delà de seuils existants (012).
- Plafond mémoire indexation : à fixer en implémentation (documenter dans `measures.md` de la slice).
- Idempotence : passage sur bibliothèque inchangée = 0 encodage.

**Constraints** : aucune écriture photo ; pas de poids dans Git ; pas de réseau ; effacement index sans toucher au catalogue utilisateur hors champ identité.

**Scale/Scope** : nouveau module ou extension `CullingCore`/`CullingMedia` (à trancher en tâches), migrations, ~15–25 fichiers, tests proportionnés (constitution VI).

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principe | Verdict |
|---|---|
| I. Trier avant IA | **Conforme** : indexation en fond ; pas de recherche UX dans cette slice. |
| II. Application native | **Conforme** : Core ML + Swift ; pas de Python runtime en production. |
| III. Originaux intacts | **Conforme** : lecture seule ; index Application Support uniquement. |
| IV. Données non confondues | **Conforme** : famille `ai_` séparée ; provenance espace vectoriel enregistrée. |
| V. Interface réactive | **Conforme** : file async, bornes, annulation ; priorité sous scan/vignettes. |
| VI. Essais proportionnés | **Conforme** : temporaires, mutations ciblées sur atomicité et non-écriture source. |

Re-contrôle après [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/) : **conforme** sans amendement obligatoire. Le texte en research § 8 est un **renforcement documentaire optionnel** uniquement ; la constitution en vigueur n’a pas été modifiée.

**Incrément T001–T018 (2026-12-08)** : `SemanticIndex`, migration `v20-catalog-instance-id`, `SemanticIndexer` + encodeur mock injectable uniquement ; **pas** de branchement `AppModel`, pas de Core ML.

## Project Structure

### Documentation (this feature)

```text
specs/041-indexation-semantique-locale-persistante/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── tasks.md
├── checklists/
│   ├── requirements.md
│   └── indexation.md
├── contracts/
│   ├── stockage.md
│   ├── etats-analyse.md
│   ├── modele-importe.md
│   ├── couples-dng.md
│   ├── concurrence.md
│   └── validation.md
└── verification.md   # créé à la clôture
```

### Source Code (planned — not created in this command)

```text
Sources/CullingCore/
├── SemanticIndex.swift          # GRDB, migrations ai_*
├── CatalogInstanceIdentity.swift
└── Catalog+Migrations.swift     # catalog_instance_id

Sources/CullingMedia/
├── SemanticIndexer.swift        # protocol + impl
├── SemanticImageEncoder.swift   # Core ML + pillow-bicubic-v1
└── SemanticIndexingScheduler.swift

Sources/MediaHubCulling/
└── AppModel+SemanticIndexing.swift  # statuts, pas UI recherche

Tests/
├── SemanticIndexStorageTests.swift
├── SemanticIndexingResumeTests.swift
├── SemanticCatalogBindingTests.swift
└── SemanticDNGJPEGTests.swift
```

**Structure Decision** : logique métier `CullingCore` + pipeline média `CullingMedia`, comme mots-clés et découverte.

## Phases (implementation — future)

| Phase | Contenu | Preuve |
|---|---|---|
| 0 | Migrations identité + schéma sémantique vide | tests ouverture / mismatch |
| 1 | Persistance états + vecteur mock | FR-004, FR-007 |
| 2 | Encodeur réel + bundle check | FR-011, contrat modèle |
| 3 | File indexation + concurrence | FR-008, US2 |
| 4 | Invalidation + couples 039 | US3, US4 |
| 5 | Effacement / rebuild | US5 |
| 6 | Qualification manuelle formats réels | US6, checklist |

**Premier incrément livrable** : fin Phase 1 (identité + stockage + reprise mock) — tâches T001–T018.

## Risk Register

| Risque | Mitigation |
|---|---|
| Pic mémoire 8 Gio | lot size adaptatif ; unload encodeur ; mesure T048 |
| Empreinte taille/date insuffisante | documenter ; extension future hash léger |
| Concurrence scan | scheduler unique priorisé |
| Modèle absent en CI | mock injecté ; test bundle opt-in |
| Constitution amendement bloqué | slice respecte principes actuels ; amendement clarifie seulement |

## Complexity Tracking

| Violation potentielle | Pourquoi | Alternative rejetée |
|---|---|---|
| Second fichier SQLite | séparation `ai_` / catalogue | table dans catalog.sqlite (IV, sauvegardes) |
| Migration catalogue | identité instance | chemin catalogue seul (restauration unsafe) |