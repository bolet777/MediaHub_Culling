# Implementation Plan : Repères de décision et sélection

**Branch**: `038-reperes-decision-selection` (répertoire de la spécification ; aucune branche git créée) | **Date**: 2026-12-07 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/038-reperes-decision-selection/spec.md`

**Statut** : spécifié et planifié le 2026-12-07. Pas d’implémentation.

## Summary

Remplacer les disques saturés à symbole blanc par des repères bronze discrets (coche, horloge, croix) sous les étoiles, afficher la photo des vignettes rejetées à l’opacité 0,50, centrer un grand X bronze incrusté sur ces vignettes, et réserver le cadre cuivre à la sélection. La grille et la liste partagent un seul style. Les commandes de l’inspecteur passent au bronze du thème ; la ligne d’état reprend les teintes des vignettes. Aucune décision, aucun fichier, aucun cache n’est modifié.

La référence de cette slice est la variante du bas de `Maquette/decision.png`. Ses titres et sa légende ne sont pas des libellés.

## Technical Context

**Language/Version** : Swift 5.9, SwiftPM, macOS 14.

**Primary Dependencies** : AppKit pour les cellules (`PhotoItem`, `PhotoListItem`, `TileView`, `DecisionMarkView` dans `Sources/MediaHubCulling/PhotoGrid.swift`) ; SwiftUI pour `DecisionChoiceCard` et la ligne d’état (`DecisionCommandBar.swift`, `DecisionPanel.swift`). Aucune dépendance nouvelle.

**Storage** : aucun. `PhotoDecision` et le catalogue ne changent pas. Le voile est une opacité de couche, et le grand X est une silhouette dessinée à la taille de la vignette. Ni l’un ni l’autre n’écrit une image.

**Testing** : XCTest, données synthétiques et fenêtre hors écran. Tests ciblés pendant le travail ; une passe `swift test` et un `swift build` à la fin. Pas de mutation : la slice n’écrit ni décision, ni original, ni transaction. Captures seulement avec `CULLING_DECISION_MARK_SNAPSHOT=<dossier>`.

**Stratégie de tests** (constitution, principe VI) : couleurs et opacité du style ; symbole et libellé grille et liste ; opacité de la couche image seule ; cadre cuivre indépendant de la décision ; réinitialisation à la réutilisation ; annonces accessibles ; commandes bronze et états déjà distingués par `DecisionChoiceStyle`. L’essai de [quickstart.md](quickstart.md) et VoiceOver restent distincts des tests et des captures. L’assertion de teinte dans `testRejectStaysACrossAndTheStarsAreNotAScore` (`Tests/MediaHubCullingTests/DecisionPresentationTests.swift`) n’est pas affaiblie : les nouvelles teintes doivent continuer à satisfaire « conserver plus vert, à revoir plus chaud, rejeter plus rouge ».

**Target Platform** : macOS 14+, application sandboxée.

**Project Type** : application de bureau native.

**Performance Goals** : changer une décision ne recharge pas la vignette ni ne décode. Le voile est une propriété de `CALayer` sur la couche image déjà affichée. Le grand X est redessiné avec la taille de la vignette, sans filtre sur la photo et sans rechargement. La virtualisation et `cancelLoading()` restent ceux de la slice 012 et de la slice 034.

**Constraints** : `Scripts/run-app.sh` et `Scripts/install-app.sh` inchangés. Pas d’installation dans `/Applications`. Pas de bibliothèque personnelle. Les cadres de `NoteCellView` et `ListRowView` (bande 18 pt, disque 16 pt, vignette de liste 32 pt) ne bougent pas.

**Scale/Scope** : présentation des cellules déjà virtualisées, ligne d’état et commandes de décision de l’inspecteur. Le visualiseur, la comparaison et l’aperçu détaillé ne reçoivent ni le voile ni le grand X.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principe | Verdict |
|---|---|
| I. Trier et retrouver | **Conforme** : les repères rendent le tri lisible sans analyse. |
| II. Application native | **Conforme** : AppKit pour la grille et la liste, SwiftUI pour l’inspecteur. Aucune dépendance vers MediaHub, Timeline ou Facet. |
| III. Originaux intacts | **Conforme** : aucun fichier de photo n’est écrit. Le voile ne touche pas les octets. |
| IV. Données non confondues | **Conforme** : aucune table, aucune nouvelle valeur. La présentation ne devient pas une décision. |
| V. Interface réactive | **Conforme** : le style est synchrone sur des cellules déjà là. Les chargements de vignettes restent annulables, hors du travail ajouté. |
| VI. Essais proportionnés | **Conforme** : tests ciblés sur le style, le voile, le cadre et les annonces ; une passe complète en fin de slice ; pas de mutation ; essai manuel et captures séparés. |

Re-contrôle après [research.md](research.md), [data-model.md](data-model.md) et [contracts/](contracts/) : **inchangé**. Aucun principe n’est écarté.

**Écart signalé** (constitution, gouvernance) : le cadre de sélection passe de pêche `#F6AE8F` (`TileView`, `layer?.borderColor = Theme.nsPeach`) à cuivre `#C8825F`, parce que la demande et la variante du bas de `Maquette/decision.png` nomment un cadre cuivre. `Maquette/maquette2.png` reste la référence générale ; les étoiles restent pêche et cuivre. `docs/02-architecture.md` n’est pas réécrit : il n’y fixe pas la couleur du cadre. Les disques saturés `#30B25C`, `#D98E1F` et `#DC4B4B` de `Theme.nsDecisionDisc` sont retirés au profit des teintes de [research.md](research.md).

## Project Structure

### Documentation (this feature)

```text
specs/038-reperes-decision-selection/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── tasks.md
├── checklists/requirements.md
├── checklists/presentation.md
├── checklists/accessibilite.md
├── contracts/reperes.md
├── contracts/voile.md
├── contracts/selection.md
└── contracts/inspecteur.md
```

`verification.md` et `captures/` se rédigent à l’implémentation et à l’essai, pas dans cette commande.

### Source Code

```text
Sources/MediaHubCulling/
├── DecisionMarkStyle.swift     # NOUVEAU : teintes, fonds, opacité du voile, cuivre de sélection
├── Theme.swift                 # MODIFIÉ : nsDecisionDisc et nsDecisionTint délèguent au style
├── PhotoGrid.swift             # MODIFIÉ : disque teinté, voile sur imageLayer, cadre cuivre, annonces
├── DecisionCommandBar.swift    # MODIFIÉ : icônes des commandes en Theme.copper
└── DecisionPanel.swift         # MODIFIÉ : ligne d’état aux teintes du style

Tests/MediaHubCullingTests/
├── DecisionMarkStyleTests.swift
├── DecisionMarkGridTests.swift
├── DecisionVeilTests.swift
├── DecisionSelectionChromeTests.swift
├── DecisionCommandBronzeTests.swift
├── DecisionAccessibilityTests.swift
└── DecisionMarkSnapshotTests.swift   # ignoré sans CULLING_DECISION_MARK_SNAPSHOT
```

`Sources/CullingCore/` et `Sources/CullingMedia/` ne changent pas. `ThumbnailLoader` ne change pas.

**Structure Decision** : un module de style sans vue, consommé par le disque AppKit, le cadre, le voile et la ligne d’état SwiftUI. Les commandes ne consomment que `Theme.copper`, pour ne pas reprendre les trois teintes. La liste n’a pas de second dessin : `PhotoListItem` garde `DecisionMarkView` et `TileView`.

## Complexity Tracking

Aucune exception à la constitution.
