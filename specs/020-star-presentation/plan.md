# Plan — 020 montrer les étoiles sur la grille

**Branch**: `020-star-presentation` | **Date**: 2026-12-03 | **Spec**: [spec.md](spec.md)

**Input**: Spécification validée le 2026-12-03. Filtre « Étoiles » en haut de la grille, note effective sous les vignettes, étoiles informatives, pastilles de décision conservées.

**Réalisation** : implémentée le 2026-12-03, close le 2026-12-04. Voir [verification.md](verification.md). Les trois contrôles manuels passent ce jour-là, distincts des tests.

## Summary

Le filtre et la note affichée existent. Cette slice les rend visibles. Le bouton « Étoiles », à côté de « Mots-clés », ouvre les sept choix déjà livrés et appelle le même filtre. Fermé, il porte le nom du choix actif. « Retirer le filtre » reste le seul retrait. Sous chaque vignette, une bande peint la clé déjà produite pour toute la bibliothèque : 1 à 5 étoiles cuivre et pêche, cinq vides, ou « À vérifier ». La cellule ne relit pas le fichier, ne recalcule pas la priorité et n'observe pas le catalogue. Un changement de note met à jour la bande visible sans recharger la grille.

## Technical Context

**Language/Version**: Swift 5, macOS 14

**Primary Dependencies**: SwiftUI pour le bouton, AppKit pour la grille déjà en place

**Storage**: aucun. Pas de table, pas de migration. La note vient de `displayedRatingKey`, déjà calculée.

**Testing**: XCTest. Tests ciblés pendant le travail, puis une passe `swift test` et une compilation `swift build`. Aucune mutation : la slice ne protège pas une transaction nouvelle. Attentes asynchrones bornées par les aides déjà en place. Les trois contrôles manuels restent distincts des tests.

**Stratégie de tests** (constitution, principe VI) : tests ciblés sur le bouton, la bande, la disposition minimale et l'absence de rechargement ; une passe complète et une compilation à la fin ; aucune mutation ; essais graphiques non exécutés par l'agent.

**Target Platform**: macOS, application sandboxée existante

**Project Type**: application de bureau

**Performance Goals**: changer une note ne recharge pas les autres vignettes et ne déplace pas le défilement. La bande ne déclenche aucune lecture.

**Constraints**: pas de lecture de fichier par vignette, pas de souscription au catalogue par vignette, pas de nouveau calcul de priorité, pas d'écriture, pas de changement de sandbox. Fenêtre minimale 1 020 × 640 inchangée. `./Scripts/run-app.sh` seule commande d'ouverture.

**Scale/Scope**: un bouton, une bande par cellule visible. Pas de vue agrandie, pas de comparaison, pas de score, pas de badge « Meilleur choix ».

## Constitution Check

*GATE: passé avant la recherche, revu après le dessin.*

| Principe | Cette slice |
|---|---|
| I Trier et retrouver | le filtre déjà livré devient trouvable, et la note se lit sur la grille |
| II Application native | SwiftUI pour le bouton, AppKit pour la grille |
| III Originaux intacts | aucune écriture |
| IV Données non confondues | la bande montre la note affichée, elle ne la recalcule pas |
| V Lectures externes | aucune lecture nouvelle |
| VI Essais temporaires | dossiers et catalogues temporaires ; trois contrôles manuels tenus à part |

Pas de violation. Pas de table. La constitution et la sandbox ne changent pas.

## Project Structure

### Documentation (this feature)

```text
specs/020-star-presentation/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/bande-etoiles.md
├── tasks.md
├── analysis.md
└── verification.md
```

### Source Code (repository root)

```text
Sources/MediaHubCulling/
├── KeywordFilterBar.swift    # bouton « Étoiles »
├── NoteFilterSection.swift   # bande : traduction de la clé déjà calculée
├── PhotoGrid.swift            # bande sous l'image, mise à jour sans rechargement
├── LibraryWindow.swift        # passe les clés à la grille
├── MediaHubCullingApp.swift   # choisir une étoile ferme la liste des mots-clés
└── Theme.swift                # cuivre AppKit, à côté de la pêche déjà là

Tests/MediaHubCullingTests/
├── NoteBandTests.swift
├── StarGridTests.swift
└── StarLayoutTests.swift
```

**Structure Decision**: tout reste dans l'application. Aucun type nouveau dans le catalogue. La clé entière existe déjà (`displayedRatingKey`) : -1 à vérifier, 0 sans note, 1 à 5 étoiles.

## Complexity Tracking

Aucune violation à justifier.
