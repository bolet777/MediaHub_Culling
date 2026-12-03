# Implementation Plan : Lecture technique de quelques photos

**Branch**: `013-technical-reading` | **Date**: 2026-12-02 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/013-technical-reading/spec.md`

**Statut** : **close le 2026-12-03.** La voie Python ([experiment-report.md](experiment-report.md)) est **non retenue**. La réimplémentation Swift est livrée : migration `v8-technical`, demande sur une sélection figée, calcul en arrière-plan, annulation, panneau « Indicateurs techniques ». Ce n'est pas une exécution de Facet ni une analyse IA. Droits de sandbox inchangés. Le dépôt Facet n'est pas modifié. Validation manuelle dans [verification.md](verification.md).

## Summary

La personne demande une lecture de **netteté** et d'**exposition** sur une à douze photos sélectionnées. Le calcul, dans le processus sandboxé, est la variance du laplacien intérieur et trois indicateurs d'histogramme. C'est une réimplémentation : `formula_id` `culling-swift/laplacian-interior-4/mean-shadow29-highlight225`. `parameter_id` `srgb8-white-matte-exif-long-edge-1600-area` vaut pour les pixels en mémoire et les fichiers non réduits ; un fichier réduit par ImageIO porte `srgb8-white-matte-exif-long-edge-1600-imageio`. Ce n'est pas une sortie Facet ni une analyse IA. La livraison écrit `ai_technical` et affiche « Indicateurs techniques ». La validation manuelle du 2026-12-03 est dans [verification.md](verification.md).

## Technical Context

**Language/Version** : Swift 5.9. Aucun Python pour cette slice.

**Primary Dependencies** : SwiftUI, AppKit, GRDB, ImageIO, CoreGraphics, déjà présents. Pas de roue, pas de modèle, pas d'OpenCV, pas de SciPy.

**Storage** : table `ai_technical` (migration `v8-technical`), séparée de `cull_decision` et de `cull_member`. Pas de note sur 10. `cull_decision` n'est pas écrite par la lecture.

**Testing** : XCTest ciblés sur images synthétiques, avec des résultats attendus calculés à part des cas simples. La copie sandboxée d'essai lance le même calcul, hors du parcours normal.

**Stratégie de tests** (constitution, principe VI) : tests ciblés pendant le développement ; une passe complète et une compilation à la fin. La clôture du 2026-12-02 suit cette méthode allégée : 1 242 tests, 37 ignorés par conception, 0 échec, puis compilation de `.build/app-test/MediaHubCulling.app`. Les deux mutations nommées plus tôt (« une lecture ne modifie pas `cull_decision` », « le dossier de photos ne change pas ») n'ont pas été rejouées ; `TechnicalCatalogTests` vérifie que la décision reste identique. L'expérimentation, les tests et l'essai manuel restent trois comptes rendus.

**Target Platform** : macOS 14+, application sandboxée.

**Project Type** : application de bureau, plus un adaptateur Python hors du paquet Swift.

**Performance Goals** : mesurer le temps et la mémoire d'une à douze images synthétiques. Aucun seuil produit n'est fixé par cette mesure.

**Constraints** : pas d'écriture dans les originaux, les sidecars, `.mediahub/`, la base Facet personnelle, digiKam. Droits de sandbox inchangés. Un indicateur n'est pas un verdict. Deux conditions de calcul différentes ne sont pas présentées comme comparables, ni comme un score Facet.

**Scale/Scope** : 1 à 12 photos par demande. JPEG et PNG seulement. Autre format : erreur, sans nombre. Grand côté analysé 1 600 px au plus, sans agrandissement.

## Constitution Check

| Principe | Avant conception | Après conception |
|---|---|---|
| I. Trier avant l'analyse | Passe. L'analyse est une demande explicite sur une sélection. Le parcours sans elle reste entier. | Passe. L'interface est le résultat visible. L'expérimentation peut arrêter la suite ; elle n'est pas livrée à la place de l'interface. |
| II. Native et autonome | Passe. Swift seul. Pas de Python, pas de changement de droits. | Passe. Le calcul est dans le processus sandboxé. Le tri n'en dépend pas. |
| III. Originaux intacts | Passe. Lecture seule. | Passe. L'essai n'écrit que dans son dossier temporaire ou le conteneur d'essai. |
| IV. Données non confondues | Passe. Pas de table pendant l'essai. Aucune colonne de décision. | Passe. `formula_id` propre à la réimplémentation. Pas une colonne Facet. |
| V. Lectures externes, interface réactive | Passe. Pas de base Facet personnelle. | Passe. L'essai quitte avant l'interface. L'intégration ultérieure reste hors de ce fil. |
| VI. Essais proportionnés | Passe. Synthétique, temporaire, pas de photothèque réelle. | Passe. Tests ciblés, plus une copie sandboxée d'essai. Pas de campagne de mutations. |

Aucune violation à justifier.

## Project Structure

### Documentation (this feature)

```text
specs/013-technical-reading/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/lecture-technique.md
├── spec.md
└── tasks.md
```

### Source Code (repository root)

```text
Sources/CullingMedia/TechnicalIndicators.swift          # réimplémentation, hors parcours normal
Sources/MediaHubCulling/TechnicalExperimentLaunch.swift # copie d'essai uniquement, quitte avant l'interface
Tests/CullingMediaTests/TechnicalIndicatorsTests.swift
Engine/PIN, Scripts/technical-experiment.py             # trace de la voie Python, non exécutée
```

**Structure Decision** : le calcul vit dans `CullingMedia` pour être testé sans fenêtre. Le lanceur d'essai ne s'active qu'avec `--technical-experiment` et quitte avant le modèle. Pas de migration.

## Complexity Tracking

Aucune violation de la constitution.

## Plan recommandé

1. Conserver le bilan Python ([experiment-report.md](experiment-report.md)) et ne plus poursuivre cette voie pour la slice.
2. Documenter les formules natives ([research.md](research.md), voie retenue) avant le code.
3. Expérimentation isolée : tests synthétiques et copie sandboxée d'essai, droits actuels.
4. Bilan. Arrêt avant migration, tables et interface. La suite est une décision séparée.

## Historique

Le plan du matin visait un adaptateur vers `get_sharpness_data` et `get_histogram_data`. La sonde a montré qu'aucun Python compatible n'est visible depuis la sandbox. Cette voie est close pour la slice, sans changer les droits.
