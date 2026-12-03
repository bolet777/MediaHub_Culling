# Tasks: Indicateurs techniques en chips lisibles

**Input**: [plan.md](plan.md), [spec.md](spec.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/chips.md](contracts/chips.md), [quickstart.md](quickstart.md)

**Statut**: **close le 2026-12-03.** T001 à T013 faites. T014 reste ouverte : l'accord du même jour valide la slice sans détailler les cinq gestes de [quickstart.md](quickstart.md). Ils ne sont pas cochés. Commit local, aucun push.

**Tests**: demandés. Frontières de catégories, disposition, phrases. Pas d'expérimentation sur images. Pas de campagne de mutations.

## Format

`- [ ] T000 [P?] [US?] Description avec chemin`

## Phase 1 — Setup

**But**: ne rien installer.

- [x] T001 Confirmer qu'aucun paquet, aucune migration et aucun argument nouveau ne sont ajoutés. Ne pas modifier `Package.swift`, `Scripts/run-app.sh`, le bac à sable, ni un fichier d'image. Le travail tient dans les chemins de [plan.md](plan.md).

## Phase 2 — Fondations

**But**: la fonction pure `chips-v1`, avant tout dessin. Bloque les stories.

**Indépendant**: des nombres entrent, quatre mots sortent. Aucun fichier ouvert.

- [x] T002 Écrire `Sources/CullingMedia/TechnicalChipRules.swift`. Appliquer [data-model.md](data-model.md) : `PresentationRule.version`, `SharpnessChip.badge` depuis `StoredMeasure.laplacianVariance`, `LuminanceChip.badge` avec `LuminanceChip.lowerCut` et `LuminanceChip.upperCut` depuis `StoredMeasure.meanLuminance`, `ToneQuantity.badge` avec `ToneQuantity.fewCut` et `ToneQuantity.largeCut` depuis `StoredMeasure.shadowProportion` et `StoredMeasure.highlightProportion`. Ne pas modifier `StoredMeasure.formulaID` ni `StoredMeasure.parameterID`. Ne pas appeler le décodage. Ne pas écrire le catalogue.
- [x] T003 Écrire `Tests/CullingMediaTests/TechnicalChipRulesTests.swift`. Frontières : luminance 0, 0,39, 0,40, 0,60, 0,61, 1 ; parts 0, 0,04, 0,05, 0,20, 0,21, 1 pour l'ombre et pour la lumière ; variance absente, 0 et un nombre positif. Les littéraux sont ceux de [data-model.md](data-model.md). Aucune image. Le test ne dit pas que les mots sont justes en photographie.

**Checkpoint**: T003 vert avant de toucher au panneau.

## Phase 3 — User Story 1 : chips à la place des chiffres (P1)

**But**: une lecture réussie montre quatre mots et la phrase « Description des mesures, pas un verdict. »

**Indépendant**: un enregistrement synthétique déjà réussi, sans fenêtre.

- [x] T004 [US1] Dans `Sources/CullingMedia/TechnicalJob.swift`, faire de `TechnicalMeasureRow.value` le badge, et du résumé « Netteté : Non évaluée » ou « Netteté : Indisponible ». Renommer le libellé du premier niveau en « Luminosité ». Garder `showsNumbers` pour « les quatre lignes sont là ». Les mots viennent de T002.
- [x] T005 [US1] Dans `Tests/CullingMediaTests/TechnicalJobTests.swift`, attendre les badges au lieu des chiffres dans `rows.value`, parce que la règle d'affichage a changé. Garder l'assertion sur les mots interdits (`équilibr`, `bouché`, `brûlé`, `excellente`, `floue`, `doublon`). Les phrases nouvelles doivent passer cette assertion sans la retirer.
- [x] T006 [US1] Dans `Sources/MediaHubCulling/PhotoPreview.swift`, dessiner le badge selon [contracts/chips.md](contracts/chips.md) : capsule cuivre unique, icônes cuivre, pas de `Color.green` ni de `Color.red`, accessibilité « nom : badge ». Ajouter la ligne « Description des mesures, pas un verdict. » seulement quand les quatre lignes sont montrées.

## Phase 4 — User Story 2 : nombres dans le détail (P1)

**But**: le détail porte les quatre nombres, les limites et `PresentationRule.version`.

**Indépendant**: le même enregistrement que US1, en lisant `details` plutôt que les badges.

- [x] T007 [US2] Dans `Sources/CullingMedia/TechnicalJob.swift`, ajouter les lignes de [contracts/chips.md](contracts/chips.md) dans l'ordre, y compris « Affichage chips-v1. » pour `PresentationRule.version`. Réutiliser `TechnicalCopy.compact`, `luminanceValue` et `percent`. Ne pas changer `StoredMeasure.formulaID` ni `StoredMeasure.parameterID`, ni leurs textes déjà livrés. Ne pas marquer une ligne périmée.
- [x] T008 [US2] Dans `Tests/CullingMediaTests/TechnicalJobTests.swift`, vérifier que le détail contient les quatre nombres, les trois phrases de limite, « Affichage chips-v1. », la formule et les paramètres. Le premier niveau, lui, ne contient pas ces nombres.

## Phase 5 — User Story 3 : états sans chip (P1)

**But**: attente, absence, périmé, échec et limites restent des messages, sans badge.

**Indépendant**: chaque état sur un enregistrement synthétique, sans les stories de dessin.

- [x] T009 [US3] Étendre `Tests/CullingMediaTests/TechnicalJobTests.swift` : attente, fichier différent, paramètres refusés, échec générique et les codes de limite déjà livrés laissent `rows` vide et `details` vide. Variance absente sur une lecture autrement réussie : badge « Indisponible » et les trois autres chips. Ne pas modifier les textes d'état dans `Sources/CullingMedia/TechnicalJob.swift` s'ils sont déjà ceux du contrat. Ne pas toucher `Sources/MediaHubCulling/TechnicalReadingSession.swift` pour l'avertissement de conditions différentes.

## Phase 6 — User Story 4 : colonne et comparaison (P2)

**But**: la fenêtre minimale ne s'élargit pas. Le résumé de comparaison n'a pas la variance. Pas de Doublons.

**Indépendant**: la disposition se juge dans la fenêtre de test déjà montée. Le résumé se juge sur la chaîne `summary`.

- [x] T010 [US4] Dans `Tests/MediaHubCullingTests/TechnicalReadingLayoutTests.swift`, mesurer « Luminosité » + « Plutôt sombre », « Tons sombres » + « Modérés » ou « Nombreux », et « Netteté » + « Non évaluée » dans les 280 pt utiles. Le même essai couvre la comparaison et la vue agrandie. `fittingSize.width` reste au plus 1 200. Si un couple dépasse, ajuster la marge du badge dans `Sources/MediaHubCulling/PhotoPreview.swift` sans changer le mot et sans élargir la fenêtre.
- [x] T011 [US4] Vérifier `Sources/MediaHubCulling/PhotoComparison.swift` : il affiche `summary` sans y ajouter un nombre. Le test de T005 couvre le texte. Aucune ligne « Doublons » dans `Sources/MediaHubCulling/PhotoPreview.swift`.

## Phase 7 — Finition

- [x] T012 Dans `Tests/README.md`, une ligne pour `TechnicalChipRulesTests` : frontières de `chips-v1`, nombres synthétiques, pas une preuve photographique. Ne pas réécrire l'historique des slices précédentes.
- [x] T013 Une passe `swift test` et une compilation, une fois T002 à T012 faites. Filtres ciblés pendant le travail : `TechnicalChipRulesTests`, `TechnicalJobTests`, `TechnicalReadingLayoutTests`. Pas de seconde passe si la première est verte et qu'aucun fichier n'a changé ensuite. Pas de mutation. Pas de photothèque personnelle.
- [ ] T014 Les cinq gestes de [quickstart.md](quickstart.md) restent non cochés. L'accord du 2026-12-03 valide la slice et autorise la clôture sans les détailler.

## Dépendances

- T001 avant tout le reste.
- T002 avant T003. T003 avant T004.
- T004 avant T005, T006, T007.
- T007 avant T008.
- T004 avant T009.
- T006 avant T010.
- T005 avant T011.
- T012 et T013 après T003, T005, T008, T009, T010.
- T014 après T013, et seulement quand une personne demande l'essai.

US2 et US3 touchent `TechnicalJob.swift` et `TechnicalJobTests.swift` après US1. US4 touche la disposition après le dessin.

## Parallèle

- T006 (dessin) et T007 (textes de détail) peuvent avancer ensemble une fois T004 posé, si les deux éditions de fichiers différents sont tenues : T007 reste dans `TechnicalJob.swift`, T006 dans `PhotoPreview.swift`.
- T009 (états) et T010 (disposition) peuvent suivre en parallèle après leurs préalables.

## Stratégie

Le plus petit incrément utile est T002 à T006 : les quatre chips d'une lecture réussie. Le détail (US2) et les états (US3) suivent avant l'essai manuel. US4 empêche la fenêtre de s'élargir et le chiffre de revenir dans la comparaison.

Pas de commit tâche par tâche. La clôture du 2026-12-03 est demandée par l'utilisateur. Elle ne coche pas les cinq gestes. Aucun push.

Hors de ces tâches : formules, seuils 29 et 225, export, Doublons, notes sous les vignettes, corpus réel, environnement Facet.
