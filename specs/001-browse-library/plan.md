# Implementation Plan: Parcourir une bibliothèque

**Branch**: `001-browse-library` | **Date**: 2026-12-01 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/001-browse-library/spec.md`

## Summary

L'utilisateur choisit un dossier, en voit les photos dans une grille, en
sélectionne une, et retrouve cette bibliothèque au relancement. Le dossier
absent ou inaccessible reste compréhensible. Aucun original n'est modifié.

Approche : application Swift sandboxée, fenêtre SwiftUI, grille AppKit,
catalogue SQLite privé via GRDB, découverte et vignettes hors du thread
d'interface. Le détail des choix est dans [research.md](research.md).

## Technical Context

**Language/Version**: Swift 5.9, macOS 14

**Primary Dependencies**: SwiftUI, AppKit, ImageIO, GRDB (SwiftPM, MIT). Aucun paquet MediaHub, aucun Python, aucun modèle.

**Storage**: SQLite WAL dans Application Support du conteneur sandbox. Vignettes dans Caches. Signets de sécurité dans `Bibliotheque.bookmark`.

**Testing**: XCTest sur dossiers temporaires générés. Essai manuel dans [quickstart.md](quickstart.md).

**Target Platform**: macOS 14, application de bureau sandboxée

**Project Type**: desktop-app

**Performance Goals**: SC-001 seulement. Premières vignettes avant la fin de la découverte, 30 photos atteignables en moins de 30 secondes. Les cibles à 100 000 photos de l'étude ne s'appliquent pas.

**Constraints**: Lecture seule sur les dossiers choisis. Pas d'écriture implicite. Travail lourd annulable. Pas de bibliothèque réelle dans les tests. Pas de distribution.

**Scale/Scope**: Une personne, quelques dossiers, essai d'environ 30 photos. Une fenêtre.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principe | Avant recherche | Après conception |
|---|---|---|
| I. Trier et retrouver avant l'analyse | Passe. Aucune fonction d'analyse. | Passe. L'aperçu ne montre pas d'analyse. |
| II. Application native et autonome | Passe. Swift, SwiftUI et AppKit selon l'étude. Aucune autre application requise. | Passe. Pas de cible MediaHubReader. |
| III. Originaux intacts et collections virtuelles | Passe. Droit de lecture seule. Pas de collection dans cette slice. | Passe. Le contrat et SC-005 vérifient l'absence d'écriture. |
| IV. Catalogue propre et données non confondues | Passe. Catalogue du conteneur, séparé des autres applications. | Passe. Seules `src_root` et `src_asset` sont créées. |
| V. Lectures externes et interface réactive | Passe. Pas de création de fichier externe. Découverte hors interface. | Passe. Annulation à la fermeture et au changement de contexte. |
| VI. Essais proportionnés | Passe. Dossier temporaire et essai manuel distincts des paliers futurs. | Passe. Tests ciblés, pas de test qui recopie l'interface. |
| Hypothèses ouvertes | Passe. Facet, licences et personnes ne sont pas tranchés. | Passe. Ils restent hors de cette slice. |
| Contraintes acquises | Passe. macOS 14, SQLite, sandbox, maquette 2 (référence visuelle). | Passe. GRDB est le choix d'implémentation recommandé par l'étude. |

Aucune violation. Les écarts avec le schéma et le premier geste de l'étude
sont des reports de slice, écrits dans [research.md](research.md), sections 8
et 9. Ils ne changent pas les décisions d'architecture.

## Project Structure

### Documentation (this feature)

```text
specs/001-browse-library/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── parcours-bibliotheque.md
└── tasks.md
```

### Source Code (repository root)

```text
Package.swift
Config/MediaHubCulling.entitlements
Sources/CullingCore/
Sources/CullingMedia/
Sources/MediaHubCulling/
Tests/Support/
Tests/CullingCoreTests/
Tests/CullingMediaTests/
```

**Structure Decision**: Paquet SwiftPM à trois cibles, comme le découpage de
`docs/02-architecture.md`, section 5, réduit à ce que cette slice utilise.
`CullingCore` tient le catalogue et les entités. `CullingMedia` parcourt les
dossiers et prépare les vignettes. `MediaHubCulling` est l'application.
`MediaHubReader`, `DigiKamSnapshot` et `CullingEngineClient` ne sont pas
créés.

## Complexity Tracking

Aucune violation de la constitution à justifier.

## Écarts signalés

- L'étude ouvre le premier parcours par six gestes, dont les mots-clés et les
  décisions (`docs/03-plan.md`, section 1). Cette slice n'en fait que le
  parcours. Résolution proposée : livrer les autres gestes dans les slices
  suivantes, sans réécrire l'étude.
- L'étude affiche toujours Collections et À trier. Cette slice ne les montre
  pas tant qu'elles ne font rien. Résolution proposée : les ajouter avec la
  slice qui les rend utilisables.
- Le sous-titre du `README.md` présentait l'application comme fondée sur
  l'IA. Il est aligné à l'implémentation : « Trier et retrouver ses photos,
  avec une assistance IA facultative ».
- Les mentions de `Maquette/maquette1.png` comme référence (constitution 1.0.0,
  étude, `specs/README.md`, `README.md`) contredisaient la demande de suivre
  `Maquette/maquette2.png` pour le style. Résolu : `maquette2.png` est la
  référence visuelle validée, la constitution passe en 2.0.0 (MAJOR : la règle
  de référence change de sens) et les documents concernés sont alignés. Seuls
  les éléments opérationnels de la slice sont repris (barre latérale
  Bibliothèques, grille, aperçu) : le périmètre fonctionnel est inchangé.
