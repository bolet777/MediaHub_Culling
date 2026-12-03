# Implementation Plan: Indicateurs techniques en chips lisibles

**Branch**: aucune | **Date**: 2026-12-03 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/017-technical-chips/spec.md`

**Statut**: **close le 2026-12-03**. Accord de l'utilisateur le même jour dans [verification.md](verification.md). Cet accord ne détaille pas les cinq gestes. Commit local, aucun push.

## Summary

Le premier niveau du panneau remplace les quatre chiffres par quatre chips. La netteté n'est pas notée : la chip dit « Non évaluée », ou « Indisponible » si la variance est absente ou inutilisable. La luminosité et les parts de tons deviennent des mots, selon la règle d'affichage `chips-v1`, justifiée dans [research.md](research.md). Les nombres, la formule, les paramètres et les limites d'interprétation restent dans « Détails du calcul ». Les mesures enregistrées ne sont ni recalculées ni invalidées. L'export des décisions n'est pas préparé.

## Technical Context

**Language/Version**: Swift 5.9, macOS 14 minimum

**Primary Dependencies**: SwiftUI et AppKit déjà en place. Aucune dépendance ajoutée. Facet n'est pas appelé.

**Storage**: Table `ai_technical` inchangée. Pas de migration. Pas de nouvelle colonne. `chips-v1` n'est pas un `formula_id` ni un `parameter_id`.

**Testing**: XCTest. Règle pure sur des nombres. Une assertion de disposition dans la fenêtre hors écran déjà utilisée. Pas d'image personnelle.

**Stratégie de tests** (constitution, principe VI) : méthode allégée. Tests ciblés (`TechnicalChipRulesTests`, `TechnicalJobTests`, `TechnicalReadingLayoutTests`), puis une passe `swift test` et une compilation. Aucune campagne de mutations : le panneau ne écrit ni décision ni fichier ; les tests existants qui comparent les décisions restent la garde. Pas d'expérimentation sur images. Checklist manuelle de cinq gestes, distincte des tests, non exécutée. L'application n'est pas lancée pour calibrer des seuils.

**Target Platform**: macOS 14 et plus, application déjà sandboxée. La sandbox ne change pas.

**Project Type**: application macOS native

**Performance Goals**: la règle est un calcul sur quatre nombres déjà en mémoire. Pas de décodage supplémentaire. Pas de seconde analyse.

**Constraints**: originaux, sidecars, catalogue des décisions, application installée, environnement Facet et `Scripts/run-app.sh` intacts. Pas de parcours d'une photothèque personnelle. Pas de vert ni de rouge de verdict.

**Scale/Scope**: un fichier de règle pur, le constructeur de présentation déjà livré, le dessin des lignes du panneau, les tests qui attendent encore un chiffre dans la ligne. Pas de nouvelle formule. Pas d'export.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principe | Constat |
|---|---|
| I. Trier avant l'analyse | Les chips aident à lire une mesure. Elles ne décident pas. Pas de note sous les vignettes, pas de Doublons, pas de meilleur cliché. |
| II. Application autonome | Swift uniquement. Aucun moteur ajouté. |
| III. Originaux intacts | Aucune écriture dans un dossier de photos. L'export, qui en exigerait une, reste hors de cette slice. |
| IV. Données non confondues | La mesure reste dans `ai_technical`. La règle d'affichage n'est pas une mesure. Les décisions ne sont pas écrites. |
| V. Lecture seule, interface réactive | Pas de nouveau droit. Pas de travail lourd ajouté. L'attente et l'annulation déjà livrées restent. |
| VI. Essais proportionnés | Frontières de catégories sur des nombres synthétiques. Disposition dans la fenêtre de test existante. Pas de mutations, pas de corpus réel, checklist courte. |

Après le contrat d'affichage : les mêmes portes tiennent. Aucune violation à justifier.

## Project Structure

### Documentation (this feature)

```text
specs/017-technical-chips/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/
│   └── chips.md
├── checklists/requirements.md
└── tasks.md
```

### Source Code (repository root)

```text
Sources/CullingMedia/
├── TechnicalChipRules.swift     # nouveau : mots de chips-v1, sans décodage
└── TechnicalJob.swift           # présentation : chips, détail, résumé

Sources/MediaHubCulling/
├── PhotoPreview.swift           # lignes à chip, cuivre, pas de vert ni de rouge
└── PhotoComparison.swift        # lit déjà summary ; ne pas y remettre la variance

Tests/CullingMediaTests/
├── TechnicalChipRulesTests.swift  # nouveau : frontières
└── TechnicalJobTests.swift        # les lignes n'attendent plus le chiffre brut

Tests/MediaHubCullingTests/
└── TechnicalReadingLayoutTests.swift  # largeur, libellés les plus longs
```

**Structure Decision**: pas de nouveau paquet, pas de table, pas de script. `showsNumbers` garde son rôle actuel : les quatre lignes sont montrées, ou elles ne le sont pas. Le chiffre quitte `TechnicalMeasureRow.value` pour le détail. Renommer ce drapeau élargirait la slice sans changer l'usage.

## Complexity Tracking

Aucune violation de la constitution.

## Méthode allégée

- Pas d'expérimentation : la règle lit des nombres déjà définis. Un essai d'images revérifierait les formules, qui ne doivent pas changer, et ne prouverait pas les mots.
- Pas de calibration. Si une révision photographique est souhaitée plus tard, elle s'arrête et demande un dossier de copies, un nombre de fichiers et l'usage autorisé. Elle ne s'ouvre pas seule.
- Les tests existants qui comparent des lignes pour reconnaître la même photo (`TechnicalAutomaticAppTests`) restent. Ils ne doivent pas être affaiblis. S'ils attendent encore un chiffre brut, l'attente change parce que la règle d'affichage a changé, et le nombre correspondant doit alors être cherché dans le détail.
- `./Scripts/run-app.sh` reste la seule commande de lancement pour la personne. `swift test` et `swift build` restent les commandes de vérification déjà utilisées. Aucun nouveau lanceur.
