# Implementation Plan: Indicateurs HEIC 10 bits et HDR

**Branch**: `016-heic-hdr-indicators` | **Date**: 2026-12-03 | **Statut** : **close le 2026-12-03**. Validation manuelle limitée dans [verification.md](verification.md). Commit local, aucun push. La restriction à macOS 26.7.3 reste un suivi, non commencé.

**Input**: Feature specification from `/specs/016-heic-hdr-indicators/spec.md`

**Note** : état de la préparation. L'implémentation et la clôture sont dans [verification.md](verification.md).

## Summary

Obtenir les quatre indicateurs sur une image d'analyse SDR sRGB en 8 bits, explicitement définie, sans modifier les originaux et sans présenter ce rendu comme équivalent aux lectures JPEG, PNG ou HEIC 8 bits déjà admises. Le rendu r2 demande la vignette SDR, la luminance fondée sur la carte, puis le dessin sRGB 8 bits et les formules déjà livrés. Il n'affirme pas qu'une carte a été ignorée. Une profondeur supérieure à 8 bits n'est pas du HDR. Une information absente, un bitmap qui n'est pas l'image d'analyse, ou plusieurs images sans rôle établi restent sans nombre, avec un message qui nomme la cause. Cette voie est branchée, sur la seule version de système essayée, macOS 26.7.3. La slice est close le 2026-12-03. Étendre cette version exacte avant une diffusion ou une mise à niveau du système est un suivi, non commencé.

## Technical Context

**Language/Version**: Swift 5.9, macOS 14 minimum

**Primary Dependencies**: ImageIO et Core Graphics, déjà utilisés. Core Image n'est pas ajouté pour v1. Aucun Facet.

**Storage**: Table `ai_technical` existante. Pas de migration. Nouveaux identifiants de paramètres seulement. Les échecs restent des `error_code`, distincts des décisions.

**Testing**: XCTest, fixtures temporaires. La sonde précède tout branchement dans l'admission.

**Stratégie de tests** (constitution, principe VI) : tests ciblés pendant le développement futur ; une passe complète et une compilation isolée seulement à la fin d'une implémentation. Aucune campagne de mutations : l'intégrité des octets est une assertion directe, pas une mutation du dépôt. Attentes asynchrones bornées. L'essai sur copies d'appareil est manuel, ultérieur, et distinct des tests. Cette préparation ne lance aucun test.

**Target Platform**: macOS 14 et plus. Deux identifiants selon que la clé de luminance liée à la carte de gain existe ou non.

**Project Type**: application macOS native, SwiftUI et AppKit déjà en place

**Performance Goals**: le plafond de 100 000 000 pixels pondérés reste avant le décodage. Pas de seconde analyse automatique.

**Constraints**: originaux et sidecars intacts ; sandbox inchangée ; `./Scripts/run-app.sh` reste le seul lancement utilisateur ; pas d'installation dans `/Applications` ; pas de téléchargement.

**Scale/Scope**: une conversion, deux identifiants, des messages plus précis. Pas de nouvelle formule. Pas de note globale.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principe | Constat |
|---|---|
| I. Trier avant l'analyse | Les indicateurs restent une aide. Aucun nombre n'entre dans l'écran avant les critères de poursuite. Pas de décision automatique. |
| II. Application autonome | Swift et ImageIO. Facet n'est pas appelé. |
| III. Originaux intacts | La conversion lit. Elle n'écrit pas à côté des photos. L'expérimentation future n'écrit que dans un dossier temporaire de test. |
| IV. Données non confondues | Même table d'analyse. Condition nouvelle distincte. Décisions, collections, mots-clés et personnes non écrits. |
| V. Lecture seule, interface réactive | Pas de nouveau droit. Le calcul reste hors de l'interface, annulable comme aujourd'hui. |
| VI. Essais proportionnés | Fixtures synthétiques pour la sonde. Copies d'appareil seulement plus tard, choisies par la personne, hors des tests automatisés. Pas de campagne de mutations. |

Après le dessin des contrats : les mêmes portes tiennent. Aucune violation à justifier.

## Project Structure

### Documentation (this feature)

```text
specs/016-heic-hdr-indicators/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   ├── conversion.md
│   └── messages.md
├── checklists/requirements.md
└── tasks.md
```

### Source Code (repository root)

```text
Sources/CullingMedia/
├── AnalysisRenderPolicy.swift        # versions essayées et options r2 ; les formules n'y sont pas
├── TechnicalAdmission.swift          # candidat, conteneur à plusieurs images, HEIC 8 bits déjà admis
├── TechnicalIndicators.swift         # formules inchangées ; chemin r2 séparé du HEIC déjà admis
├── TechnicalJob.swift                # phrases, tentative unique d'un ancien deepColor
└── TechnicalAnalysisConversion.swift # sonde historique, non appelée par l'application

Sources/MediaHubCulling/
└── TechnicalReadingSession.swift     # comparaison et tenue automatique déjà livrées, à ne pas affaiblir

Tests/CullingMediaTests/
├── HEICAnalysisConversionExperimentTests.swift
├── TechnicalAdmissionTests.swift
├── HEICIndicatorTests.swift
└── TechnicalJobTests.swift
```

**Structure Decision**: pas de nouveau paquet ni de nouvelle table. La sonde future vit à côté de l'admission actuelle et ne la remplace pas. L'écran n'est touché qu'après les critères de [research.md](research.md), section 6.

## Complexity Tracking

Aucune violation de la constitution.
