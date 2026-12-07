# Implementation Plan: Inspecteur latéral compact

**Branch**: `035-inspecteur-lateral-compact` (répertoire de la spécification ; cette commande n’a pas créé de branche git) | **Date**: 2026-12-07 | **Spec**: [spec.md](spec.md)

**Input**: [spec.md](spec.md), constitution 2.9.0, captures jointes et `Maquette/droite.png`.

## Summary

Les quatre blocs sous la décision et la note deviennent la même ligne : chevron, titre, résumé, et « + » seulement pour les collections. L’encadré des indicateurs disparaît. Le titre visible devient « Détails techniques ». Les pastilles de mots-clés tiennent sur une ligne, avec « +N » pour le reste. Collections et personnes montrent un compteur, y compris 0, quand ce compteur est vrai. Les phrases d’attente, d’échec et d’incomplétude restent.

Aucune fonction d’ajout de mot-clé ou de personne n’est créée : elle n’existe pas. Le « + » des collections réutilise le menu manuel actuel. Ouvrir ou fermer n’écrit rien. L’état ouvert ou fermé vit dans l’inspecteur, pas dans le catalogue, et survit au changement de photo. Décision, note, conflit, options, comparaison et scripts ne changent pas.

## Technical Context

**Language/Version**: Swift 5, macOS 14

**Primary Dependencies**: SwiftUI pour les quatre sections. AppKit pour la grille, déjà en place. Le menu d’ajout reste un `Menu` SwiftUI. Aucune dépendance nouvelle.

**Storage**: aucun. Pas de table, pas de migration, pas de préférence. L’état de dépliage est en mémoire dans la vue de l’inspecteur et disparaît avec le processus.

**Testing**: XCTest, `@testable import MediaHubCulling`. Résumé de pastilles en fonction pure. Disposition dans une fenêtre hors écran, comme `TechnicalReadingLayoutTests`. Captures seulement avec `CULLING_INSPECTOR_SNAPSHOT`.

**Stratégie de tests** (constitution, principe VI) : tests ciblés du résumé, du dépliage et de la disposition pendant le travail ; une passe `swift test` et une compilation `swift build` à la fin ; aucune mutation (pas de transaction nouvelle, pas d’écriture de fichier, pas de migration) ; attentes déjà bornées par les aides des tests de disposition ; l’essai visuel de [quickstart.md](quickstart.md) et VoiceOver restent distincts des tests.

**Target Platform**: macOS, application sandboxée existante

**Project Type**: application de bureau

**Performance Goals**: déplier une section ne relit pas les fichiers et ne recalcule pas les indicateurs. Le choix des pastilles visibles se fait sur des largeurs déjà mesurées, sans parcours de dossier.

**Constraints**: taille minimale 1 020 × 640 inchangée. Colonne d’aperçu 340 pt inchangée. `Theme.swift`, le catalogue, `Scripts/run-app.sh` et `Scripts/install-app.sh` inchangés. Pas de commit. Rien dans `/Applications`. Constitution et sandbox inchangées. Aucune écriture dans un dossier de photos.

**Scale/Scope**: quatre sections d’une colonne. Les règles de mots-clés, de personnes, de collections et de lecture technique restent.

## Constitution Check

*GATE: passé avant la recherche. Revu après le dessin, plus bas.*

| Principe | Avant la recherche |
|---|---|
| I Trier et retrouver | L’inspecteur reste utilisable. Le gain est la place et la tenue commune. Aucune analyse nouvelle. |
| II Application native | SwiftUI pour la structure. AppKit pour la grille. Aucune dépendance nouvelle. |
| III Originaux intacts | Aucune écriture de fichier. L’ajout à une collection reste virtuel et déjà livré. |
| IV Données non confondues | L’état ouvert ou fermé n’est pas une donnée du catalogue. Mots-clés, personnes et indicateurs gardent leur provenance. |
| V Lectures externes | Aucune lecture nouvelle. Déplier n’ouvre pas un fichier. |
| VI Essais temporaires | Fenêtre hors écran et fonction pure. L’essai visuel est séparé. |

Pas de violation. Le tableau de complexité ne s’applique pas.

**Écart signalé, hors constitution.** Le contrat de la slice 017 (`specs/017-technical-chips/contracts/chips.md`) fige le titre « Indicateurs techniques » et la carte. Cette slice remplace ce titre par « Détails techniques » dans l’inspecteur et retire la carte. Le calcul, les phrases des commandes, « Détails du calcul » et la ligne de résumé dans la comparaison restent. `docs/02-architecture.md` ne fige pas ce titre. Résolution : la spécification de cette slice l’emporte pour l’en-tête et la carte ; elle ne réécrit pas l’étude.

## Project Structure

### Documentation (this feature)

```text
specs/035-inspecteur-lateral-compact/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/ligne.md
├── contracts/resumes.md
├── contracts/actions.md
├── spec.md
└── checklists/requirements.md
```

`tasks.md` viendra de `/speckit-tasks`. Il n’est pas créé ici.

### Source Code (repository root)

```text
Sources/MediaHubCulling/
├── InspectorFold.swift            # état pur et résumé de pastilles
├── InspectorSection.swift         # ligne commune : chevron, titre, résumé, commande
├── PhotoPreview.swift             # état au-dessus de l’identité de la photo ; détails techniques sans carte
├── KeywordPanel.swift             # en-tête compact, pastilles, contenu actuel une fois ouvert
├── CollectionMembershipPanel.swift # compteur et menu « + » ; plus de seconde ligne d’ajout
├── PersonPanel.swift              # compteur ou phrase courte ; contenu actuel une fois ouvert
└── Theme.swift                    # inchangé

Sources/CullingMedia/TechnicalJob.swift   # TechnicalCopy.title devient « Détails techniques » ; les autres phrases restent
Sources/CullingCore/                      # inchangé
Scripts/run-app.sh                        # inchangé
Scripts/install-app.sh                    # inchangé

Tests/MediaHubCullingTests/
├── InspectorSummaryTests.swift    # largeurs synthétiques, +N, troncature logique
├── InspectorFoldTests.swift       # mémoire, photo suivante, aucune écriture
├── InspectorLayoutTests.swift     # fenêtre minimale, libellés longs, zones séparées
└── InspectorSnapshotTests.swift   # captures sur demande
```

**Structure Decision**: l’application existante. La règle « quelles pastilles tiennent » est un type pur dans `MediaHubCulling`, pas dans `CullingCore`, parce qu’elle ne change pas la lecture des métadonnées. L’état de dépliage est un `@State` de `PhotoPreview`, pas un champ de `AppModel` et pas une table : `PreviewBody` porte `.id(photo.id)` et remettrait à zéro un état placé en dessous.

## Dessin

### Ligne commune

`InspectorSection` compose le chevron et le titre dans un seul bouton de repliage, puis le résumé, puis la commande de fin. Le résumé et la commande ne sont pas dans le bouton : les activer ne replie pas. Hauteur minimale de ligne 32 pt. Le « + » et « +N » ont une zone d’au moins 28 × 28 pt. Séparateur `Theme.separator` entre les sections. Pas de fond `Theme.card` autour des détails techniques.

`TechnicalCopy.title` vaut « Détails techniques ». Il sert aussi au titre montré quand aucune photo n’est sélectionnée. `detailsTitle`, `readAction`, `rereadAction`, `runningAction` et `cancelAction` ne changent pas.

### Mémoire

`PhotoPreview` tient un `EtatDepliage`. Le passer à `PreviewBody` ne le remet pas à zéro quand `photo.id` change. Fermer « Détails techniques » ne force pas `calculationDetailsOpen` à faux. Aucun `UserDefaults`, aucune colonne.

Le focus n’est pas déplacé vers l’inspecteur lors d’un changement de photo. `PhotoGrid` ne change pas : les raccourcis partent déjà seulement si la grille est le premier répondeur. Les commandes de ces quatre sections deviennent focalisables. Les boutons de décision, de note et d’options restent `focusable(false)`.

### Résumés

`ResumeMotsCles` reçoit les largeurs mesurées des pastilles, la largeur du créneau et la largeur de « +N ». Il prend le plus long préfixe qui laisse « +N » dans le créneau quand il reste des mots-clés. S’il n’y a qu’un mot-clé, il est montré, tronqué par la vue s’il dépasse, sans « +N ». L’ordre est celui de `PhotoKeywordInfo.keywords`.

`CompteurCollections.count` est `selectedPhotoCollections.count`. `CompteurPersonnes.count` n’est publié que pour `.withPeople`, ou `.noPerson` sans `isPotentiallyIncomplete`. Les autres états publient `StatutLecture.text`, la phrase déjà rendue par `KeywordPanel.statusText` ou `PeopleText.status`.

`MarqueAvertissement.visible` est vrai quand des pastilles ou un compteur sont affichés et qu’un avis, une anomalie, un visage sans nom ou une région invalide existe déjà. Le symbole est `info.circle` ou `exclamationmark.triangle`, déjà utilisés. Le paragraphe reste dans le contenu ouvert.

### Actions

Le « + » est le `Menu` de `CollectionMembershipPanel`, libellé visible « + », libellé accessible « Ajouter à une collection », sans indicateur de menu. Son contenu ne change pas : collections manuelles, coche et désactivation si la photo y est déjà, séparateur, « Nouvelle collection… ». Il n’est pas recopié dans le contenu ouvert.

Mots-clés et personnes n’ont pas de « + ». Leurs contenus ouverts gardent le filtre, la vue de personne, « Copier le nom », les avis et les retraits.

La section Collections reste absente si `selectionCount >= 2`. `GroupActionPanel` et son menu « Ajouter la sélection à une collection… » ne sont pas modifiés. Sans photo, `PhotoPreview` garde la branche actuelle, avec le nouveau titre.

`PhotoComparison` continue d’afficher `technicalPresentation.summary` dans son bandeau. Ce n’est pas une des quatre sections.

## Constitution Check (après le dessin)

Les six principes restent tenus. Pas de table, pas de fichier écrit, pas de fonction métier nouvelle. L’écart avec le contrat de la slice 017 est toujours limité au titre et à la carte de l’inspecteur. Aucun amendement.

## Complexity Tracking

Aucune violation à justifier.
