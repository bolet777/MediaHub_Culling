# Implementation Plan: Gestion des mots-clés depuis l’inspecteur

**Branch**: `036-mots-cles-inspecteur` (répertoire de la spécification ; cette commande n’a pas créé de branche git) | **Date**: 2026-12-07 | **Spec**: [spec.md](spec.md)

**Input**: [spec.md](spec.md), constitution 2.10.0, inspecteur compact de [035-inspecteur-lateral-compact](../035-inspecteur-lateral-compact/spec.md).

## Summary

La section « Mots-clés » garde la ligne compacte de la slice 035 et gagne un « + » qui ouvre un sélecteur. La personne ajoute un mot-clé déjà connu de la bibliothèque affichée, ou le crée si la recherche ne retourne rien, et l’associe aux photos sélectionnées au moment du « + ». Plusieurs ajouts se font sans refermer le sélecteur. Une sélection multiple distingue les mots-clés communs et partiels.

Les mots-clés lus restent dans `src_keyword` et `src_tag`, remplacés à chaque lecture. Les associations choisies dans Culling sont une table `cull_keyword`, non effacée par une relecture ni par la reconstruction de l’index. L’affichage et les filtres réunissent les deux.

L’écriture dans les photos suit l’exception 2.10.0 : accord propre aux mots-clés, ajout dans les champs admis, sans sidecar, sans retirer un mot-clé déjà présent.

## Technical Context

**Language/Version**: Swift 5, macOS 14

**Primary Dependencies**: SwiftUI pour la section et le sélecteur. AppKit pour la grille, déjà en place. GRDB pour la migration. Aucune dépendance nouvelle.

**Storage**: catalogue SQLite privé. Migration `v18-cull-keyword`, une table `cull_keyword`. `src_keyword` et `src_tag` restent la lecture des fichiers. Pas de préférence nouvelle. L’état ouvert du sélecteur et `EtatDepliage.keywordsOpen` restent en mémoire.

**Testing**: XCTest, données synthétiques et catalogue temporaire. Règles pures, catalogue, modèle, disposition hors écran. Pas de bibliothèque personnelle.

**Stratégie de tests** (constitution, principe VI) : tests ciblés des règles, de la migration, du filtre, de la relecture et de la disposition pendant le travail ; une passe `swift test` et une compilation `swift build` à la fin ; une mutation ciblée possible, sur copie jetable, pour la transaction qui crée et associe et pour l’absence d’écriture dans le dossier de photos ; sinon les tests observent le résultat. Attentes asynchrones déjà bornées par les aides existantes. L’essai visuel de [quickstart.md](quickstart.md) et VoiceOver restent distincts des tests.

**Target Platform**: macOS, application sandboxée existante

**Project Type**: application de bureau

**Performance Goals**: ouvrir le sélecteur et filtrer sa liste ne relit aucun fichier. L’association écrit le catalogue, pas le dossier de photos. Le résumé commun / partiel se calcule sur la sélection affichée, pas sur toute la bibliothèque.

**Constraints**: taille minimale 1 020 × 640 inchangée. Colonne d’aperçu 340 pt inchangée. `Theme.swift`, `Scripts/run-app.sh` et `Scripts/install-app.sh` inchangés. Pas d’implémentation dans cette révision. Pas de commit, pas de push, rien dans `/Applications`. Constitution et sandbox inchangées. Aucun sidecar. L’écriture des mots-clés dans les originaux attend un amendement.

**Scale/Scope**: une section de l’inspecteur, le vocabulaire d’une bibliothèque, la sélection du résultat affiché. Pas de suppression d’association, pas de renommage, pas de fusion, pas d’écriture XMP.

## Constitution Check

*GATE: passé avant la recherche. Revu après le dessin, plus bas.*

| Principe | Avant la recherche |
|---|---|
| I Trier et retrouver | Ajouter et retrouver un mot-clé est un usage direct, sans analyse. |
| II Application native | SwiftUI pour la section et le sélecteur. AppKit pour la grille. Aucune dépendance nouvelle. |
| III Originaux intacts | Passe sous l’exception 2.10.0 : activation distincte, fichiers pris en charge seulement, ajout sans retrait silencieux, aucun sidecar, pixels et autres métadonnées conservés, relecture avant succès. |
| IV Données non confondues | Le mot-clé lu (`src_`) et l’association choisie (`cull_`) restent deux faits. Une relecture ne remplace que le premier. |
| V Lectures externes | Le signet d’écriture et les choix « notes » et « décisions » ne sont pas utilisés. Pas de fichier créé à côté des photos. |
| VI Essais temporaires | Catalogue et images synthétiques temporaires. L’essai visuel est séparé. |

Pas de violation. L’exception 2.10.0 est écrite dans la constitution le 2026-12-07, après accord. Elle ne change pas les exceptions de note et de décision. Le tableau de complexité ne s’applique pas.

**Point de contrat, non bloquant.** `storeKeywordRead` efface et réécrit `src_tag` pour la photo. Y ranger un ajout local le ferait disparaître à la relecture, ce que la spécification interdit. Le périmètre tient sans écrire dans les fichiers : l’association vit dans `cull_keyword`. Détail dans [research.md](research.md), décision 1.

## Project Structure

### Documentation (this feature)

```text
specs/036-mots-cles-inspecteur/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/consultation.md
├── contracts/selecteur.md
├── contracts/persistance.md
├── contracts/ecriture-mots-cles.md
├── spec.md
├── checklists/requirements.md
└── tasks.md
```

### Source Code (repository root)

```text
Sources/CullingCore/
├── KeywordAssociation.swift     # nom saisi, identité, présence commun / partiel
├── CatalogKeywordAssociation.swift # migration, association, réunion pour la lecture
├── CatalogKeywords.swift        # relecture et reconstruction n’effacent pas cull_keyword ; filtre réuni
├── Catalog.swift                # enregistrement de v18-cull-keyword
└── Keyword.swift                # comparaison déjà livrée, non réécrite

Sources/MediaHubCulling/
├── KeywordPanel.swift           # résumé de sélection, « + », sélecteur
├── KeywordAssociationPicker.swift # recherche, liste, création
├── PhotoPreview.swift           # la section mots-clés lit la sélection ; le dépliage reste
├── MediaHubCullingApp.swift     # cible capturée, erreurs, filtre
└── InspectorSection.swift       # ligne déjà livrée, réutilisée

Tests/
├── CullingCoreTests/KeywordAssociationRulesTests.swift
├── CullingCoreTests/KeywordAssociationCatalogTests.swift
├── MediaHubCullingTests/KeywordAssociationModelTests.swift
└── MediaHubCullingTests/KeywordAssociationLayoutTests.swift
```

`Theme.swift`, `Scripts/`, les personnes, les collections et l’écriture de note ou de décision ne sont pas des fichiers de cette slice, sauf une assertion de non-régression qui les relit.

**Structure Decision**: l’application existante, trois cibles déjà là. Pas de nouveau paquet.

## Complexity Tracking

Aucune violation à justifier.

## Phase 0 — Recherche

Faite dans [research.md](research.md). Aucun `NEEDS CLARIFICATION` restant. La règle d’unicité existe : `KeywordNormalization.comparisonForm`. Le vocabulaire est celui de `keywords(inLibrary:)`.

## Phase 1 — Dessin

- [data-model.md](data-model.md) : `NomSaisi`, `AssociationCulling`, `CibleAjout`, `PresenceMotCle`, `LectureSelection`, `SelecteurMotsCles`.
- [contracts/consultation.md](contracts/consultation.md) : ligne fermée, liste ouverte, commun et partiel.
- [contracts/selecteur.md](contracts/selecteur.md) : « + », recherche, création, cible figée.
- [contracts/persistance.md](contracts/persistance.md) : réunion, relecture, filtre. L’association survit sans écriture de fichier.
- [contracts/ecriture-mots-cles.md](contracts/ecriture-mots-cles.md) : matrice, champs, rapprochement, verrou. Autorisé par l’exception 2.10.0. Un format ou une structure reste hors écriture réussie tant que ses tests ne passent pas. Le constat du 2026-12-07 est dans ce contrat : nom plat et chemin hiérarchique déjà présent, admis sur JPEG, PNG, TIFF et HEIC ImageIO. La famille HEIC « XMP sans marge » est restaurée, pas annoncée comme écrite.
- [quickstart.md](quickstart.md) : commandes et résultats attendus, sans code de production.

## Constitution Check (après le dessin)

| Principe | Après le dessin |
|---|---|
| I | Le sélecteur et le filtre sont essayables sur une bibliothèque temporaire. |
| II | Pas de dépendance nouvelle. Le sélecteur n’est pas un menu qui se ferme à chaque choix : le contrat le dit, parce que plusieurs ajouts sont demandés. |
| III | L’exception 2.10.0 couvre l’écriture décrite par `ecriture-mots-cles.md`. Elle n’étend pas les accords des notes ni des décisions. |
| IV | `cull_keyword` n’est pas rempli par `storeKeywordRead`. Une pastille unique ne fusionne pas les deux enregistrements. |
| V | Aucune création de sidecar. Le travail d’association est une écriture de catalogue, courte, sur le fil déjà utilisé pour les autres écritures de catalogue. |
| VI | Les tests cités dans `quickstart.md` fabriquent leurs dossiers. Les assertions de la slice 035 qui interdisent « Ajouter un mot-clé » changent parce que la règle change ; le dire dans la vérification, au moment de l’implémentation. |

**Écart avec [docs/02-architecture.md](../../docs/02-architecture.md), non réécrit.** La ligne qui dit que Culling est un simple lecteur des mots-clés (section 3) n’est pas le schéma plus bas, qui esquisse déjà `cull_tag`. Cette slice réalise l’association côté `cull_`, sous le nom `cull_keyword`, avec le `path_key` déjà utilisé, et ne reprend pas le champ `origin` de l’esquisse (`from_file` doublerait `src_tag`, `from_ai` est hors périmètre). L’étude n’est pas réécrite.

**Écart avec la slice 035, voulu.** Son contrat dit que les mots-clés d’une sélection multiple décrivent la photo principale, et que le libellé « Ajouter un mot-clé » n’existe pas. Cette slice remplace ces deux phrases pour la section Mots-clés seulement. Les tests `InspectorLayoutTests` qui assertent l’absence de ce libellé sont mis à jour pour la nouvelle règle, pas affaiblis pour le reste.
