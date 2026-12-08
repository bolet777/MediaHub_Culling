# Implementation Plan : Inspecteur droit simplifié

**Branch**: `040-inspecteur-droit-simplifie` (répertoire de la spécification ; aucune branche git créée) | **Date**: 2026-12-07 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/040-inspecteur-droit-simplifie/spec.md`

**Statut** : spécifié et planifié le 2026-12-07. Pas d’implémentation, pas de commit, pas de push, pas d’installation.

## Summary

L’inspecteur actuel empile : aperçu de 220 pt, nom, ligne de format, bloc de couple de cinq lignes et trois boutons, état de la décision en toutes lettres, trois cartes de 76 pt, « Sans décision », note, quatre sections, puis « Options ». Le même nom, le même format et le même « présent » reviennent plusieurs fois.

La slice **réorganise la présentation** selon [`Maquette/decision.png`](../../Maquette/decision.png) sans changer une fonction : un en-tête qui dit qui est la photo une fois ; un aperçu de 300 × 184 pt avec un sélecteur JPEG / DNG ; une décision en trois boutons bas et une gomme ; la note de 037 avec un statut d’attention ; quatre sections dans l’ordre Mots-clés, Collections, Personnes, Détails techniques ; un pied « Avance automatique / Réglages ». Chaque commande actuelle a une destination dans [contracts/correspondance.md](contracts/correspondance.md).

Une correction de présentation s’y ajoute : le statut court de la note ne dit plus « Écrite dans le fichier » pour une écriture que le fichier a dépassée ([research.md](research.md), § 5).

## Technical Context

**Language/Version** : Swift 5.9, SwiftPM, macOS 14. SwiftUI pour l’inspecteur, AppKit pour la grille (inchangé).

**Primary Dependencies** : aucune nouvelle. `Theme`, `DecisionMarkStyle`, `DecisionChoiceStyle`, `InspectorLine`, `EtatDepliage`.

**Storage** : aucun. Pas de migration, pas de table, pas de nouvelle clé de préférence ([data-model.md](data-model.md)).

**Testing** : XCTest, fenêtres hors écran, dossiers et catalogues temporaires (`TemporaryLibrary`, `CapturePairTestHost`, `SelectionTestHost`). Tests ciblés pendant le travail ; **une** passe `swift test` et **un** `swift build` à la fin. Pas de campagne de mutations sur le checkout.

**Stratégie de tests** (constitution, principe VI) :

- *Règles pures* (sans fenêtre) : contexte d’inspecteur, états de décision, fraîcheur d’écriture, statuts de note, dépliage.
- *Rendu hors écran* : géométrie à 340 pt, absence de chevauchement, états de [contracts/etats.md](contracts/etats.md).
- *Effets* : consultation, décision, note, avance automatique, préférences, ouverture de menus sans écriture (octets du dossier et lignes du catalogue comparés avant et après).
- *Souris réelle* : `sendEvent` comme `InspectorRatingClickTests`, pour le focus de la grille après un clic sur l’interrupteur.
- *Existants* : les suites des slices 015, 035 à 039 restent. Celles dont l’assertion porte sur une disposition qui change sont **adaptées parce que la règle change**, et chaque adaptation est consignée dans `verification.md` avec l’ancienne et la nouvelle assertion. Aucune assertion n’est affaiblie.
- *Hors tests automatisés* : captures hors écran (opt-in `CULLING_INSPECTOR_SNAPSHOT`), parcours réel de [quickstart.md](quickstart.md), VoiceOver, vraie bibliothèque. Ils restent **non vérifiés** tant qu’ils ne sont pas faits.

**Target Platform** : macOS 14+, application sandboxée.

**Project Type** : application de bureau native.

**Performance Goals** : aucun nouveau travail asynchrone. L’aperçu garde son contrôleur, ses annulations et sa protection contre les chargements périmés. La date et la taille sont formatées à partir de la photo déjà chargée. `freshness` compare des valeurs déjà en mémoire.

**Constraints** : panneau de 340 pt, fenêtre minimale 1 020 × 640 ; aucune cible sous 28 × 28 pt ; palette de `Theme` et de `DecisionMarkStyle` ; `Scripts/` inchangés ; pas d’installation ; pas de bibliothèque personnelle.

**Scale/Scope** : une colonne, une dizaine de fichiers source, une vingtaine de suites de tests. Aucun changement hors de l’inspecteur (grille, vignettes, barre latérale, en-tête de grille, vue agrandie, comparaison).

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principe | Verdict |
|---|---|
| I. Trier et retrouver | **Conforme** : décision et note à portée de la photo, sans analyse. La refonte rend les gestes de tri plus proches. |
| II. Application native | **Conforme** : SwiftUI et AppKit, aucune dépendance vers MediaHub, Timeline ou Facet. |
| III. Originaux intacts | **Conforme** : aucune écriture ajoutée, aucun accord modifié, aucun sidecar, aucun fichier déplacé. Les écritures de notes, de décisions et de mots-clés gardent leurs exceptions (2.3.0, 2.5.0, 2.10.0), sans les élargir. Consulter, déplier, ouvrir un menu n’écrit rien. |
| IV. Données non confondues | **Conforme** : le fichier consulté ne change pas la cible ; les bilans d’un couple restent par fichier ; le DNG n’est jamais annoncé écrit ; le statut de note ne cache plus une écriture ancienne. |
| V. Interface réactive | **Conforme** : aucun travail ajouté sur le fil d’interface ; les lectures de mots-clés, de personnes et d’indicateurs restent hors de ce fil et annulables. |
| VI. Essais proportionnés | **Conforme** : temporaires, ciblés, une passe complète, pas de mutations ; essais graphiques, parcours réel et VoiceOver distingués. |

Re-contrôle après [research.md](research.md), [data-model.md](data-model.md) et [contracts/](contracts/) : **inchangé**. Aucun principe n’est écarté. Aucun amendement.

### Écarts signalés (constitution, gouvernance)

Cette slice remplace des présentations validées. Les documents suivants ne sont **pas réécrits** ; leur résolution est cette spécification.

| Document | Ce qu’il dit | Ce que fait la slice | Raison |
|---|---|---|---|
| [docs/02-architecture.md](../../docs/02-architecture.md) § 5 (inspecteur) | quatre blocs dans l’ordre « Votre décision », « Dans le fichier », « digiKam », « Assistant IA » | « Votre décision » devient « Décision » ; la note et les sections suivent ; « digiKam » et « Assistant IA » n’existent pas encore dans l’inspecteur | demande de maquette ; les blocs absents n’ont pas de contenu |
| [035 `spec.md`, FR-001](../035-inspecteur-lateral-compact/spec.md) et [`contracts/ligne.md`](../035-inspecteur-lateral-compact/contracts/ligne.md) | ordre Détails techniques, Mots-clés, Collections, Personnes | Mots-clés, Collections, Personnes, Détails techniques | demande utilisateur |
| [035 `contracts/actions.md`](../035-inspecteur-lateral-compact/contracts/actions.md) | « Calculer à la sélection » reste dans « Options » | il passe dans « Réglages de l’inspecteur » ; « Options » disparaît | demande utilisateur |
| [035 `contracts/ligne.md`](../035-inspecteur-lateral-compact/contracts/ligne.md), ligne 29 | décision, note, conflit et options ne deviennent pas focalisables | décision et étoiles restent non focalisables ; le menu de la note, ⓘ, « Réglages » et l’interrupteur deviennent atteignables au clavier | la demande exige la navigation clavier de l’inspecteur ; garde : la grille garde le clavier après un clic ([contracts/reglages.md](contracts/reglages.md)) |
| [037 `contracts/statuts.md`](../037-section-note-compacte/contracts/statuts.md), S7 | « pas de succès si relecture stale » | le statut court applique enfin la règle ; deux statuts d’attention sont ajoutés | le libellé court contredisait le détail ([research.md](research.md), § 5) |
| [038 `spec.md`](../038-reperes-decision-selection/spec.md) (commandes de l’inspecteur) | trois cartes hautes avec lettre de raccourci | trois boutons bas sans lettre ; `DecisionChoiceStyle` et bronze inchangés ; raccourci dans l’aide et le libellé accessible | demande utilisateur |
| [039 `contracts/consultation.md`](../039-couples-dng-jpeg/contracts/consultation.md) | trois commandes de texte visible égal au nom accessible | sélecteur JPEG \| DNG de texte visible court ; noms accessibles « Voir le JPEG » et « Voir le DNG » conservés | maquette |

## Project Structure

### Documentation (this feature)

```text
specs/040-inspecteur-droit-simplifie/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── tasks.md
├── checklists/
│   ├── requirements.md
│   └── inspecteur.md
└── contracts/
    ├── correspondance.md
    ├── entete-apercu.md
    ├── decision.md
    ├── note.md
    ├── organisation.md
    ├── reglages.md
    ├── etats.md
    └── accessibilite.md
```

Produits à l’implémentation, pas dans cette commande : `baseline.md` (hauteur de référence), `adaptations.md` (tests adaptés), `captures/avant/`, `captures/apres/`, `verification.md`.

### Source Code

```text
Sources/MediaHubCulling/
├── InspectorModels.swift            # NOUVEAU : InspectorContext, en-tête, ligne compacte, sélecteur, décision compacte (valeurs pures)
├── InspectorHeader.swift            # NOUVEAU : en-tête, boîte d’aperçu, sélecteur JPEG | DNG, ligne compacte, bouton d’agrandissement, détails « 2 fichiers »
├── InspectorFooter.swift            # NOUVEAU : « Avance automatique », « Réglages », feuille
├── PhotoPreview.swift               # MODIFIÉ : composition (en-tête, décision, note, sections, pied) ; retire CoupleCaptureSection, PreviewOptions, nom et ligne de format
├── DecisionPanel.swift              # MODIFIÉ : titre « Décision », sans ligne d’état ; DecisionAdvanceToggle déplacé dans le pied
├── DecisionCommandBar.swift         # MODIFIÉ : boutons bas, gomme, présentation d’attention de la note, menu de groupe, FileWriteCopy.freshness
├── GroupActionPanel.swift           # MODIFIÉ : mêmes zones que la photo seule ; retire boutons « Sans note », « Reprendre » et le menu d’ajout
├── NoteCompactPresentation.swift    # MODIFIÉ : fraîcheur d’écriture, deux statuts, needsAttention
├── InspectorFold.swift              # MODIFIÉ : fileDetailsOpen
├── CollectionMembershipPanel.swift  # MODIFIÉ : variante groupe (« + » = ajout de la sélection)
├── MediaHubCullingApp.swift         # MODIFIÉ : fournit la fraîcheur à NoteCompactInput ; menu d’en-tête réutilise showSeparately / regroup
├── KeywordPanel.swift, PersonPanel.swift   # inchangés (ordre déplacé par PhotoPreview)
└── Theme.swift                      # inchangé

Tests/MediaHubCullingTests/
├── Inspector*Tests.swift            # NOUVEAUX : voir tasks.md
├── InspectorTestHost.swift          # NOUVEAU (support)
└── (suites existantes)              # certaines adaptées, consignées dans verification.md
```

Les fichiers de `CullingCore` et `CullingMedia`, `Scripts/`, `Package.swift` et le catalogue ne sont pas modifiés.

**Structure Decision** : les règles de présentation sont des valeurs pures (`InspectorModels.swift`) testées sans fenêtre ; les vues les consomment. Le seul changement de logique est la fraîcheur d’écriture dans `NoteCompactPresentation`, qui reste pure et testable par table. `PhotoPreview` ne garde que la composition.

## Phases de conception

- **Phase 0 — Recherche** : [research.md](research.md). Aucune question bloquante.
- **Phase 1 — Conception** : [data-model.md](data-model.md), [contracts/](contracts/), [quickstart.md](quickstart.md). Contrôle de couverture : chaque commande actuelle de `DecisionCommandID`, des identifiants `couple-*`, `technical-reading-*`, `group-*` et de `PreviewOptions` est dans [contracts/correspondance.md](contracts/correspondance.md), § 7.
- **Phase 2 — Tâches** : [tasks.md](tasks.md).

## Risques et garde-fous

| Risque | Garde-fou |
|---|---|
| Compacité obtenue en réduisant cibles ou polices | SC-008 (aucune cible plus petite qu’avant ni sous 28 pt), tailles minimales testées, test de hauteur seulement sur la mesure de référence |
| Une commande disparaît | correspondance.md et assertion par ligne (SC-004) |
| La grille perd le clavier après un clic dans l’inspecteur, ou le clavier perd sa place après une activation | clic : `requestGridFocus` ; clavier : pas de reprise ([contracts/focus.md](contracts/focus.md)) ; tests d’événements synthétiques, réserve réelle dans verification.md |
| Statut de note trompeur | S7a et S7b, propriété « jamais S7 si non frais » |
| Un geste de consultation écrit | test de non-écriture : octets et catalogue comparés |
| Un couple présenté comme écrit en entier | bilan par fichier conservé, test sur le libellé |
| Tests adaptés pour les faire passer | `adaptations.md` avant et après, assertion ancienne conservée dans la note |
| Captures prises pour un essai réel | captures dans un dossier distinct, libellé « hors écran » ; parcours réel séparé |

## Complexity Tracking

Aucune exception à la constitution. Sept écarts de documents antérieurs sont signalés ci-dessus et résolus par la spécification.
