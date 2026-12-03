# Tasks: Indicateurs HEIC 10 bits et HDR

**Statut** : **close le 2026-12-03.** Validation manuelle de l'utilisateur le même jour, consignée dans `verification.md`, séparée des tests. La sonde v1 et l'identifiant `ParameterIdentity.value` ne sont pas la voie de production. Les cases T005 à T014 restent le plan v1 d'avant le rendu r2 : elles ne sont pas la livraison validée. Commit local, aucun push.

**Suivi, non commencé** : la restriction à macOS 26.7.3 nécessitera une politique d'extension avant diffusion ou mise à niveau du système.

**Input**: Design documents from `/specs/016-heic-hdr-indicators/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/, quickstart.md

**Tests**: demandés par la spécification et par la préparation. Fixtures temporaires seulement.

**Organization**: une phase par récit, après une sonde qui bloque l'ouverture des nombres.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: fichier distinct, sans dépendance sur une tâche inachevée
- **[Story]**: récit de `spec.md`
- Les chemins sont ceux du dépôt

## Phase 1: Setup

**Purpose**: poser la sonde sans la brancher à l'écran

- [x] T001 Créer `Sources/CullingMedia/TechnicalAnalysisConversion.swift`, non appelé par l'application, avec le dictionnaire d'options de `contracts/conversion.md`

---

## Phase 2: Foundational

**Purpose**: expérimentation bornée. Elle bloque les nombres des récits 1, 2 et 4.

**⚠️ CRITICAL**: si un critère de `research.md`, section 6, est faux, T006, T008 et le branchement des identifiants v1 ne commencent pas.

- [x] T002 Écrire `Tests/CullingMediaTests/HEICAnalysisConversionExperimentTests.swift` pour les dix critères de `research.md`, section 6, avant que la sonde les satisfasse
- [x] T003 Faire passer T002 dans `Sources/CullingMedia/TechnicalAnalysisConversion.swift`, en citant `AnalysisConversion.options`, `AnalysisConversion.gainMapApplied`, `AnalysisConversion.formulaID`, `AnalysisConversion.primaryIndex`, `AnalysisConversion.output` et `ParameterIdentity.value` de `data-model.md`. Ne pas modifier l'admission déjà livrée
- [x] T004 Écrire le compte rendu de la sonde dans `specs/016-heic-hdr-indicators/verification.md` : système, dictionnaire d'options, « synthétique ». Arrêt si un critère est faux

**Checkpoint** : T004 est écrit. Il ne coche pas les dix critères. Le critère 4 reste non vérifié, donc les nombres restent fermés. T006, T008 et le branchement des identifiants v1 ne commencent pas. Les messages du récit 3 ne dépendent pas de ce checkpoint ; ils ne sont pas commencés dans cette passe.

---

## Phase 3: User Story 1 - Profondeur supérieure à 8 bits (Priority: P1)

**Goal**: quatre indicateurs, ou un message qui nomme la profondeur, sans appeler cela du HDR

**Independent Test**: fixture synthétique de profondeur supérieure à 8 bits, sans signal HDR. JPEG voisin inchangé.

- [ ] T005 [US1] Étendre `Tests/CullingMediaTests/TechnicalAdmissionTests.swift` : `DepthFact.bits` supérieur à 8 ne met pas `DynamicRangeFact.state` à `high` ; `DepthFact.state` absent ou illisible ne devient pas 8 (`data-model.md`)
- [ ] T006 [US1] Après T004 seulement, brancher cette image fixe dans `Sources/CullingMedia/TechnicalIndicators.swift` avec `ParameterIdentity.value`. Le chemin HEIC 8 bits déjà admis ne reçoit pas la demande SDR

**Checkpoint**: le récit 1 se vérifie sans carte de gain et sans fichier d'appareil

---

## Phase 4: User Story 2 - Carte de gain et plage HDR (Priority: P1)

**Goal**: faits séparés. La carte n'interdit pas à elle seule. Pas de nombres si la sortie n'est pas l'image d'analyse SDR sRGB en 8 bits

**Independent Test**: trois fiches, carte présente, plage HDR, profondeur seule. Chacune a son libellé.

- [ ] T007 [US2] Étendre `Tests/CullingMediaTests/TechnicalAdmissionTests.swift` pour `GainMapFact.state` (`present`, `notReported`, `undetermined`) et `DynamicRangeFact.state` (`data-model.md`)
- [ ] T008 [US2] Après une décision ultérieure seulement, ne pas refuser une carte seulement présente. Aucun nombre si le bitmap n'est pas l'image d'analyse SDR sRGB en 8 bits. Ne pas écrire que la carte n'est pas appliquée

**Checkpoint**: le récit 2 ne reconstruit pas une scène HDR

---

## Phase 5: User Story 3 - Messages sans verdict (Priority: P1)

**Goal**: une phrase par cause. Aucun nombre nouveau. Peut avancer même si T004 échoue

**Independent Test**: les phrases de `contracts/messages.md`, sans mot de jugement

- [ ] T009 [P] [US3] Couvrir `LimitationMessage.code` et `LimitationMessage.text` dans `Tests/CullingMediaTests/TechnicalJobTests.swift`, y compris les mots déjà interdits (`data-model.md`, `contracts/messages.md`)
- [ ] T010 [US3] Remplacer la phrase qui confond la photo, la profondeur et le HDR dans `Sources/CullingMedia/TechnicalJob.swift`. Ne pas ouvrir de nombres

**Checkpoint**: les quatre causes absentes ou illisibles ont quatre phrases. Les nombres v1 restent fermés si la sonde a échoué

---

## Phase 6: User Story 4 - Conditions déjà livrées (Priority: P2)

**Goal**: JPEG, PNG et HEIC 8 bits stables. Conditions différentes non équivalentes. Pas de boucle automatique

**Independent Test**: identifiants anciens inchangés, avertissement de comparaison, octets identiques, échec déjà stocké non relancé

- [ ] T011 [P] [US4] Étendre `Tests/CullingMediaTests/HEICIndicatorTests.swift` : identifiants JPEG, PNG et HEIC 8 bits, `TypeIdentity.verified` reste non vérifié pour un conteneur adapté, `OriginalBytes.unchanged` (`data-model.md`)
- [ ] T012 [US4] Couvrir l'orientation, le plafond de pixels pondérés, une lecture périmée et l'absence de relance automatique d'un échec déjà stocké dans `Tests/CullingMediaTests/HEICIndicatorTests.swift` et `Tests/MediaHubCullingTests/TechnicalAutomaticAppTests.swift`. Ne pas affaiblir la tenue de la slice 015

**Checkpoint**: une lecture v1 ne prend pas l'identifiant `…-imageio-heif`

---

## Phase 7: Polish

**Purpose**: une passe finale, puis l'essai manuel encore différé

- [ ] T013 Une passe `swift test` et une compilation `./Scripts/run-app.sh --isolated`, sans lancer l'application et sans remplacer le bundle habituel
- [ ] T014 Laisser les copies d'appareil de `specs/016-heic-hdr-indicators/quickstart.md` non exécutées. Le lancement utilisateur, le jour venu, reste `./Scripts/run-app.sh`

Aucune tâche de mutation : le plan n'en retient pas.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup**: aucune dépendance
- **Foundational**: dépend de T001. T004 bloque T006, T008 et le branchement v1 de T012
- **Récit 3**: peut suivre T001 sans attendre T004, parce qu'il n'affiche aucun nombre
- **Récits 1, 2 et 4**: nombres seulement après T004 réussi
- **Polish**: après les récits qui ont été ouverts. Un récit fermé par la sonde ne se force pas

### User Story Dependencies

- **Récit 1**: après T004. Indépendant d'une carte de gain
- **Récit 2**: après T004. Testable par fiches même si l'encodeur n'écrit pas de carte
- **Récit 3**: indépendant de la sonde
- **Récit 4**: les régressions 8 bits se vérifient avant même l'ouverture v1 ; les identifiants nouveaux se vérifient après T006

### Parallel Opportunities

- T009 peut s'écrire en même temps que T002 : fichiers différents
- T011 peut s'écrire en même temps que T005 : fichiers différents
- T005 et T007 touchent le même fichier de tests : l'un après l'autre

## Parallel Example: User Story 3

```bash
# Phrase et sonde, fichiers distincts :
Task: "T009 messages dans Tests/CullingMediaTests/TechnicalJobTests.swift"
Task: "T002 critères dans Tests/CullingMediaTests/HEICAnalysisConversionExperimentTests.swift"
```

## Implementation Strategy

Le premier incrément livrable est le récit 3 : des messages exacts, zéro nombre nouveau. Le récit 1 n'est un incrément qu'après une sonde entièrement vraie. Le récit 2 ne s'ouvre pas classe par classe au-delà de ce que la sonde a réellement produit. Les copies d'appareil restent hors de cet incrément.

Arrêt de cette préparation : aucune de ces tâches n'est exécutée ici.

## Notes

- [P] = fichier distinct, sans dépendance ouverte
- Un critère de sonde faux n'est pas contourné en abaissant l'admission
- Les tests existants ne sont pas affaiblis
- Slice close le 2026-12-03, après la validation manuelle. Les cases T005 à T014 décrivent le plan v1 et restent non cochées
- Suivi ouvert, non commencé : politique d'extension de la version exacte macOS 26.7.3, avant diffusion ou mise à niveau du système
