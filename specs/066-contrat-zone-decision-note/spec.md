# Feature Specification: Stabiliser le contrat de la zone décision/note

**Feature Branch**: `066-contrat-zone-decision-note` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-15

**Status**: Close le 2026-12-15

**Input**: Remplacer la trentaine de paramètres de `DecisionCommandBar` par un état de présentation immuable et un groupe d'actions, construits par des builders purs de la couche application. Les vues SwiftUI se limitent au rendu. Aucune règle de décision, de note ou d'écriture ne change ; aucun changement visuel.

**Références** : [audit de complexité](../../docs/06-audit-complexite-et-slices.md), slice 066 ; [constitution](../../.specify/memory/constitution.md).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Retrouver exactement la même zone décision/note (Priority: P1)

Avec une photo, une sélection de plusieurs photos ou un couple JPEG/DNG, la personne voit les mêmes boutons de décision, la même gomme, les mêmes étoiles, la même ligne d'état de note, le même menu d'options, la même carte « Notes différentes » et le même bilan de couple qu'aujourd'hui. Clavier, VoiceOver, tailles de cible et Dynamic Type sont inchangés.

**Why this priority**: c'est le panneau le plus utilisé pendant le tri ; toute différence visible est une régression.

**Independent Test**: les suites hébergées de l'inspecteur (décision, note, couple, focus, accessibilité, géométrie du repère actif) passent sans modification d'assertion.

**Acceptance Scenarios**:

1. **Given** une photo seule, **When** le panneau s'affiche, **Then** décision active, gomme, étoiles, statut et menu sont ceux d'aujourd'hui.
2. **Given** une sélection mixte, **When** le panneau s'affiche, **Then** aucune décision n'est active, la ligne « Décisions variées » et la phrase de notes mixtes sont présentes.
3. **Given** un couple dont un seul fichier est décidé, **When** il est sélectionné seul, **Then** le bouton de la décision de la prise reste actif et le bilan par fichier reste lié à la note.
4. **Given** le clavier ou VoiceOver, **When** la personne parcourt le panneau, **Then** ordre, libellés, valeurs et focus sont inchangés.

---

### User Story 2 - Un état visible explicite, testable sans vue (Priority: P1)

L'état visible du panneau est une valeur cohérente, calculée par un builder pur à partir de faits déjà connus de l'application. On peut tester la matrice photo seule / groupe / couple sans monter de vue ni lire de fichier.

**Why this priority**: c'est le bénéfice demandé par l'audit (F4) : réduire le contrat implicite et rendre les états testables.

**Independent Test**: tests purs des builders, sur des valeurs synthétiques, couvrant la matrice photo seule, groupe uniforme, groupe mixte, couple.

**Acceptance Scenarios**:

1. **Given** les faits d'une photo seule, **When** le builder est appelé, **Then** il rend décision, activation des commandes, gomme, note, statut et actions de menu cohérents.
2. **Given** les faits d'un groupe ou d'un couple, **When** le builder est appelé, **Then** il rend la décision commune ou variée, la note uniforme ou mixte, la légende et le bilan de couple.
3. **Given** les builders, **When** on lit leurs dépendances, **Then** ils ne lisent ni n'écrivent de fichier, ni le catalogue, ni `AppModel`.

---

### User Story 3 - Une vue réduite au rendu (Priority: P2)

`DecisionCommandBar` reçoit un état et un groupe d'actions au lieu de plus de trente paramètres. Les paramètres d'un chemin d'affichage qui n'est plus atteint (ligne de stockage et boutons d'écriture du mode non compact) sont retirés du contrat.

**Why this priority**: un contrat plus court réduit le risque de branchement incohérent entre les deux appelants.

**Independent Test**: la vue compile avec un état et des actions ; les deux appelants n'assemblent plus de paramètres un à un.

**Acceptance Scenarios**:

1. **Given** `DecisionCommandBar`, **When** on lit son interface, **Then** elle reçoit un état immuable et des actions groupées.
2. **Given** les appelants `DecisionPanel` et `GroupActionPanel`, **When** ils construisent la barre, **Then** ils passent par un builder et ne calculent plus eux-mêmes la présentation.

### Edge Cases

- Aucune sélection : commandes inactives, étoiles inactives, pas de différence.
- Plusieurs photos sélectionnées dont toutes sans note : « Sans note » mis en évidence.
- Groupe dont toutes les photos sont « à vérifier » : légende « Vérifier ».
- Couple JPEG/DNG sélectionné seul avec décisions différentes : décision de la prise active.
- Notes différentes, sources contradictoires, écriture : portées par la ligne d'état compacte et le menu, inchangés.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : Libellés, valeurs accessibles, identifiants, ordre, focus, cibles de 28 ou 36 points, géométrie du repère actif et rendu Dynamic Type DOIVENT rester identiques.
- **FR-002** : Les règles de décision, de note, de différence, de fraîcheur, de couple et d'écriture NE DOIVENT PAS changer. Aucune action nouvelle.
- **FR-003** : `DecisionCommandBar` DOIT recevoir un `DecisionPanelState` immuable et un `DecisionPanelActions`.
- **FR-004** : Des builders purs DOIVENT construire l'état pour une photo seule et pour un groupe ou couple, à partir de valeurs. Ils NE DOIVENT lire ni fichier, ni catalogue, ni `AppModel`, ni vue.
- **FR-005** : Les vues appelantes NE DOIVENT plus assembler la présentation paramètre par paramètre ; elles lisent les faits dans l'application et appellent un builder.
- **FR-006** : Le code d'affichage inaccessible depuis les deux appelants (chemin non compact, carte de différence, boutons « Sans note » et de libération) et ses paramètres DOIVENT être retirés du contrat de la barre. Les fonctions pures déjà testées qu'il utilisait restent en place.
- **FR-007** : Les écritures restent déclenchées par les mêmes méthodes de l'application ; la vue ne décide d'aucune écriture.
- **FR-008** : Aucun accès privé d'`AppModel` élargi, aucune API publique, aucun texte visible nouveau.
- **FR-009** : Les assertions métier des suites `DecisionPresentation`, `DecisionCommandBronze`, `DecisionAccessibility`, `InspectorDecision`, `InspectorNote*`, `InspectorRatingClick`, `InspectorFocus`, `InspectorNoWrite`, `FileWriteFreshness` DOIVENT être préservées.
- **FR-010** : La matrice des états (photo seule, groupe uniforme, groupe mixte, couple) DOIT être testée sur les builders.
- **FR-011** : Compilation après chaque étape ; à la clôture, une compilation et une passe complète.

### Key Entities

- **DecisionPanelState** : décision active, gomme, activation des commandes, valeur accessible, ligne de décisions variées ; note affichée ou mixte, légende, activation, statut compact, actions de menu, bilan de couple.
- **DecisionPanelActions** : décider, noter, action de menu de note.
- **Faits d'une photo seule** : décision, sélection, note et légende, présentation compacte de note.
- **Faits d'un groupe** : identités ciblées, décisions, notes affichées, identité de couple seul, libération possible, bilan de couple.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : 100 % des suites citées en FR-009 passent sans modification d'assertion.
- **SC-002** : `DecisionCommandBar` a au plus 3 propriétés d'entrée (état, actions, et rien d'autre que du rendu).
- **SC-003** : Les builders sont testés pour photo seule (avec et sans sélection), groupe uniforme, groupe mixte, groupe sans note, couple et « tout à vérifier ».
- **SC-004** : La compilation de clôture et la passe complète réussissent.

## Assumptions

- `CompactDecisionState`, `GroupRatingSummary`, `NotePanelPresentation` et `NoteCompactPresentation` restent les règles existantes ; les builders les composent.
- Les propriétés calculées d'`AppModel` lues par les vues (note sélectionnée, droits d'écriture, présentation compacte) restent où elles sont : les déplacer est hors périmètre.
- `NotePanelPresentation.storage` et ses tests restent ; leur suppression éventuelle relève d'une décision séparée.
