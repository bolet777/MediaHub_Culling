---
description: "Tâches de l’inspecteur droit simplifié"
---

# Tasks: Inspecteur droit simplifié

**Input**: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/), [quickstart.md](quickstart.md)

**Prerequisites**: plan.md, spec.md. **Ajustements du 2026-12-07** (avant implémentation) : focus clavier et VoiceOver pour décisions, étoiles et réglages ([contracts/focus.md](contracts/focus.md)) ; aperçu 300 × 184 pt = référence de disposition, pas largeur fixe ; budget −30 % mesuré à conditions identiques ([baseline.md](baseline.md)) sans masquer d’alerte ; rapports d’écriture associés à leur catégorie et à chaque fichier (FR-033) ; menus sans action masqués (FR-034). Voir [analysis.md](analysis.md).

**Tests**: demandés par la spécification (FR-032, SC-004, SC-005). Les écrire pour qu’ils échouent avant le code qu’ils couvrent. Une tâche de test cite les lignes `C-xx` de [contracts/correspondance.md](contracts/correspondance.md) qu’elle couvre.

**Organization**: une phase par histoire. `PhotoPreview.swift` est modifié par US1, US2, US5 et US6 : les enchaîner sur ce fichier. `DecisionCommandBar.swift` est modifié par US3 et US4 : US3 d’abord. Les tâches de test marquées [P] écrivent des fichiers distincts.

**Garde-fous de la liste** :
- **Aucun commit, aucun push, aucune installation dans `/Applications`.** Le commit local unique de la slice (constitution, principe VI) n’est fait qu’après validation par la personne dans la vraie fenêtre.
- `Scripts/`, `Package.swift`, `Sources/CullingCore/`, `Sources/CullingMedia/` et `Theme.swift` ne sont pas modifiés.
- Aucune photothèque personnelle ; dossiers et catalogues temporaires seulement.
- Un test existant n’est modifié que si la règle qu’il vérifie change ; l’ancienne assertion est consignée dans `adaptations.md` avant la modification, jamais affaiblie.
- La compacité n’est jamais obtenue en réduisant une cible cliquable ou une police.

## Format: `[ID] [P?] [Story] Description`

## Phase 1: Setup

**Purpose**: Prendre les mesures de référence **avant tout changement de code**.

- [x] T001 Vérifier l’état de départ : `git status` ne montre que `Maquette/decision.png` (modifié par l’utilisateur) et `specs/040-inspecteur-droit-simplifie/` ; `swift build` passe. Ne rien corriger hors périmètre.
- [x] T002 Mesurer la hauteur de référence de l’inspecteur actuel, à 340 pt de large : photo JPEG seule, sections fermées, sans décision, note vide ; couple groupé ; sélection de trois photos. Utiliser le banc **conservé** `InspectorComparisonBench` / `InspectorComparisonSnapshotTests` (`CULLING_INSPECTOR_MEASURE`), qui compose `PhotoPreview` hors écran et mesure la hauteur idéale (contenu et pied) ; il est relancé à l’identique après la slice. Relever aussi la taille des cibles interactives actuelles (cartes de décision, « Sans décision », étoiles, ⓘ, menu « … », cases, en-têtes de section, « + »). Écrire les valeurs, la méthode et la date dans `specs/040-inspecteur-droit-simplifie/baseline.md` avec le budget qui en découle (−30 % pour la photo seule, SC-001). **À faire avant T011.**
- [x] T003 [P] Capturer les états actuels « avant » avec `CULLING_INSPECTOR_SNAPSHOT=specs/040-inspecteur-droit-simplifie/captures/avant swift test --filter InspectorComparisonSnapshotTests` : photo seule, couple, sélection multiple, note en conflit, panneau étroit (280 pt). Elles sont hors écran, à ne pas présenter comme un essai réel.
- [x] T004 [P] Dresser dans `specs/040-inspecteur-droit-simplifie/adaptations.md` la liste des assertions existantes qui portent sur une disposition qui change : recherche de `Votre décision`, `decision-state`, `Options`, `couple-members`, `couple-consulted`, `primary-photo-title`, `group-add-menu`, `group-panel-title`, ordre `technical` avant `keywords`, hauteur de `decision-choice-*`, dans `Tests/MediaHubCullingTests/`. Colonnes : fichier, test, assertion actuelle, raison du changement, tâche qui l’adapte. La liste est un brouillon, complétée par T013, T018, T023, T030, T034 et T040.

---

## Phase 2: Foundational

**Purpose**: Valeurs pures et support de test que toutes les histoires utilisent. Bloque les histoires.

**Checkpoint**: les tests de valeurs pures passent ; aucune vue n’a changé.

- [x] T005 [P] Écrire `Tests/MediaHubCullingTests/InspectorModelsTests.swift` : `InspectorContext` (photo seule, couple groupé, entrée séparée, groupe ; un couple groupé a deux fichiers cibles et suit les règles de groupe), `CompactDecisionState` (bouton actif seulement si toutes les décisions sont identiques ; `variedSummary` seulement si elles diffèrent), `MemberPickerState` (visible pour un couple groupé, valeur « Consulté : DNG »), `PreviewInfoLine` (format, taille, date abrégée fr_FR ; aucun « présent »), `InspectorHeaderModel` (menu vide = absent). Puis créer `Sources/MediaHubCulling/InspectorModels.swift` ([data-model.md](data-model.md)). Ne touche aucune vue.
- [x] T006 [P] Ajouter dans `Tests/MediaHubCullingTests/InspectorFoldTests.swift` des cas **nouveaux** pour `fileDetailsOpen` (défaut `false`, conservé à travers un changement de photo), sans modifier les assertions existantes ; puis ajouter le champ à `EtatDepliage` dans `Sources/MediaHubCulling/InspectorFold.swift`.
- [x] T007 [P] Écrire `Tests/MediaHubCullingTests/FileWriteFreshnessTests.swift` : pour toutes les combinaisons (taille adoptée présente ou non, date adoptée présente ou non, taille et date de la photo connues ou non, égales, écart de moins ou de plus d’une seconde), `FileWriteCopy.freshness` donne la même partition que `verifiedLine` (`fresh` / `unconfirmed` / `changed`) et `stale` reste vrai exactement quand `freshness != .fresh`. Puis ajouter `WrittenFileFreshness` et `FileWriteCopy.freshness`, et faire appeler `freshness` par `stale`, dans `Sources/MediaHubCulling/DecisionCommandBar.swift`. Aucune sortie de texte ne change.
- [x] T008 [P] Créer `Tests/MediaHubCullingTests/InspectorTestHost.swift` (support) : compose `SelectionTestHost` et `CapturePairTestHost`, publie l’inspecteur à 340 pt hors écran, retrouve les `LayoutMarker` et leurs cadres, retourne une photo de couple, de DNG seul, de nom long ; fournit `snapshotOfFolder()` (octets et dates de chaque fichier du dossier temporaire) et `catalogRowCounts()` (`cull_decision`, `cull_rating`, `cull_keyword`, `cull_file_write`, `cull_capture_pair`) pour les tests de non-écriture. Uniquement des fichiers temporaires.

---

## Phase 3: User Story 1 - Un en-tête qui dit qui est la photo, sans se répéter (Priority: P1) 🎯 MVP

**Goal**: nom une fois, aperçu entier de 300 × 184 pt, ligne compacte, bouton d’agrandissement.

**Independent Test**: une photo JPEG seule à 340 pt : nom une fois, aperçu 300 × 184 pt portrait comme paysage, « JPEG · 10,8 Mo · 7 déc. 2026 », nom de 120 caractères sur deux lignes.

- [x] T009 [P] [US1] Écrire `Tests/MediaHubCullingTests/InspectorHeaderTests.swift` (C-02, C-03, C-05, C-06) : le nom n’apparaît qu’une fois dans l’état normal ; le mot « présent » n’apparaît pas ; nom de 120 caractères sur deux lignes sans élargir la colonne ; ligne compacte au format de la maquette ; sélection multiple : sous-ligne « Photo principale · N photos sélectionnées » et plus de `primary-photo-title` ni de `group-panel-title` ; menu « … » absent pour une photo seule.
- [x] T010 [P] [US1] Écrire `Tests/MediaHubCullingTests/InspectorPreviewTests.swift` (C-01, C-04, C-07) : boîte de 300 × 184 pt (portrait, paysage, panorama, image minuscule : même boîte, image entière, jamais agrandie au-delà de sa taille) ; chargement, échec (« Image illisible »), indisponible (« Photo indisponible », atténuée) ; bouton d’agrandissement appelle `openViewer()` et son aide dit la réduction à la photo principale en sélection multiple ; l’image montrée est celle de `shown.id`. `PreviewControllerTests` reste inchangé.
- [x] T011 [US1] Créer `Sources/MediaHubCulling/InspectorHeader.swift` : en-tête (titre, sous-ligne, message de disponibilité), boîte d’aperçu de proportion 300 : 184, largeur = contenu (300 pt à 340 pt ; référence, pas largeur fixe), fond `Theme.card`, ligne compacte, bouton d’agrandissement 32 × 32 pt ([contracts/entete-apercu.md](contracts/entete-apercu.md)). Réutiliser `PreviewController` et `imageArea` sans changer leur logique. Date abrégée fr_FR. Dépend de T002, T005.
- [x] T012 [US1] Dans `Sources/MediaHubCulling/PhotoPreview.swift`, remplacer l’en-tête de `content` (aperçu 220 pt, nom, `fileSummary`, « Photo principale ») par l’en-tête de T011. Garder le message d’indisponibilité, le `LayoutMarker preview-effective-state` et la tâche `.task` de chargement. Le bloc de couple reste en place jusqu’à US2.
- [x] T013 [US1] Adapter les tests existants touchés par US1 (`InspectorLayoutTests`, `InspectorSnapshotTests` pour la hauteur de l’aperçu) ; pour chacun, noter dans `adaptations.md` l’assertion ancienne, la nouvelle et la raison. Lancer `swift test --filter 'Inspector|PreviewController'`.

**Checkpoint**: US1 se démontre seule ; mesurer la hauteur et la comparer à `baseline.md`.

---

## Phase 4: User Story 2 - Un couple DNG+JPG, deux fichiers, un seul inspecteur (Priority: P1)

**Goal**: nom commun, badge, « 2 fichiers » dépliable, sélecteur JPEG \| DNG, menu « … ».

**Independent Test**: sélectionner un couple, choisir DNG puis JPEG : même entrée, même cible, aucun fichier ni ligne de catalogue modifié ; échec du DNG jamais remplacé par le JPEG.

- [x] T014 [P] [US2] Écrire `Tests/MediaHubCullingTests/InspectorCoupleHeaderTests.swift` (C-08, C-09, C-13, C-14, C-16) : nom commun, badge « DNG + JPG », « 2 fichiers » replié ; dépliage : deux noms complets, formats, tailles, disponibilités ; « présent » jamais écrit, « illisible » et « indisponible » écrits ; membre manquant visible sans déplier ; entrée séparée : « 2 fichiers · séparés » et « Revenir au regroupement » ; le menu « … » et le dépliage appellent la même fonction (`showSeparately` / `regroup`) ; `fileDetailsOpen` conservé.
- [x] T015 [P] [US2] Écrire `Tests/MediaHubCullingTests/InspectorMemberPickerTests.swift` (C-10, C-11, C-12) : choisir DNG puis JPEG laisse `selectedPhotoID`, la sélection et `actionTargetPhotoIDs()` identiques ; valeur accessible « Consulté : DNG » ; DNG illisible : l’aperçu dit l’échec, le JPEG n’est pas montré ; segment du membre manquant désactivé ; la vue agrandie ouverte suit le fichier consulté ; avec `InspectorTestHost.snapshotOfFolder()` et `catalogRowCounts()` : rien n’est écrit. `CapturePairConsultationTests` reste inchangé.
- [x] T016 [US2] Étendre `Sources/MediaHubCulling/InspectorHeader.swift` : badge, ligne « 2 fichiers » (chevron, focalisable), détails, menu « … » (`inspector-header-menu`), sélecteur JPEG \| DNG à deux segments (hauteur 32 pt), sous `InspectorModels.swift`. Les segments appellent `model.consultJPEG` / `consultDNG` ; les noms accessibles sont « Voir le JPEG » et « Voir le DNG ».
- [x] T017 [US2] Dans `Sources/MediaHubCulling/PhotoPreview.swift`, retirer `CoupleCaptureSection` et la placer en pièces : message de membre manquant sous l’en-tête (T016), `memberWriteReport` sous le bloc de décision et de note (sa place finale sous le statut est fixée en T028). Ne supprimer aucune fonction de `CoupleCaptureSection` avant que T014 et T015 passent.
- [x] T018 [US2] Adapter les tests de couple existants dont l’assertion porte sur la disposition : `CapturePairConsultationTests`, `CapturePairWriteReportTests`, `CapturePairTargetTests` (emplacement seulement) ; noter dans `adaptations.md`. Lancer `swift test --filter 'CapturePair|Inspector'`.

**Checkpoint**: US1 et US2 fonctionnent ; la colonne ne répète plus aucun nom.

---

## Phase 5: User Story 3 - Une décision compacte et lisible (Priority: P1)

**Goal**: « Décision », gomme, trois boutons bas, ligne d’état supprimée.

**Independent Test**: photo « Conservée » : bouton actif, aucune ligne « Conservée », valeur accessible « Conservée » ; couple aux décisions différentes : aucun bouton actif et « Décisions variées ».

- [x] T019 [P] [US3] Écrire `Tests/MediaHubCullingTests/InspectorDecisionTests.swift` (C-20 à C-29) : titre « Décision » ; aucune ligne `decision-state` ; valeur accessible du groupe ; gomme « Retirer la décision » inactive sans décision, active sinon, appelle `DecisionAction.clear` ; libellés accessibles = `DecisionChoiceCopy.accessibilityLabel` ; raccourcis P, R, X, U inchangés (effet, gardes, avance) ; divergences : aucun bouton actif et « Décisions variées : … » (`GroupActionText`), identiques : bouton actif sans ligne ; `PickNoticeView` visible sous les boutons avec ses actions pour chacun de ses états.
- [x] T020 [P] [US3] Écrire `Tests/MediaHubCullingTests/InspectorDecisionLayoutTests.swift` (SC-003) : trois boutons sur une ligne à 340 pt, hauteur ≥ 36 pt, largeur ≥ 88 pt chacun ; même géométrie pour les trois états actifs ; à `DynamicTypeSize` très grand et en « sans la couleur » : mise en page verticale, libellé non tronqué ; cible de la gomme ≥ 32 pt ; `DecisionChoiceStyle.resolve` inchangé (les tests de `DecisionMarkStyleTests` passent sans modification).
- [x] T021 [US3] Dans `Sources/MediaHubCulling/DecisionCommandBar.swift`, remplacer `DecisionChoiceCard` par un bouton bas (symbole + libellé, hauteur 36 pt, repli vertical), retirer la lettre de raccourci de la face (aide et libellé accessible conservés), ajouter la gomme à droite du titre ; boutons, gomme et étoiles **focalisables** avec enrobage d’activation pointeur/clavier ([contracts/focus.md](contracts/focus.md)). Ne pas toucher `DecisionChoiceStyle` ni `DecisionMarkStyle`.
- [x] T022 [US3] Dans `Sources/MediaHubCulling/DecisionPanel.swift`, titre « Décision », supprimer `stateLine` (la valeur accessible reste), garder `PickNoticeView` sous les boutons ; dans `Sources/MediaHubCulling/GroupActionPanel.swift`, utiliser la même zone et ne montrer « Décisions variées » que si elles diffèrent. `DecisionAdvanceToggle` reste ici jusqu’à US6.
- [x] T023 [US3] Adapter les tests de décision dont l’assertion porte sur la disposition : `DecisionCommandBronzeTests`, `DecisionPresentationTests`, `DecisionAccessibilityTests`, `DecisionRejectCrossTests` (géométrie et libellé de carte seulement), `InspectorLayoutTests` ; noter dans `adaptations.md`. `DecisionShortcutTests` et `GroupShortcutTests` doivent passer **sans modification**. Lancer `swift test --filter 'Decision|GroupShortcut|Inspector'`.

---

## Phase 6: User Story 4 - Une note compacte, honnête sur l’état du fichier (Priority: P1)

**Goal**: statut d’attention, S7a et S7b, menu de groupe, bilan par fichier sous le statut.

**Independent Test**: écriture vérifiée sur un fichier modifié depuis : jamais « Écrite dans le fichier » ; clic 1 puis reclic 1 : sans note ; ouvrir un menu n’écrit rien.

- [x] T024 [P] [US4] Écrire `Tests/MediaHubCullingTests/InspectorNoteStatusTests.swift` (C-34, C-43) : S7 pour `fresh` ; S7a pour `changed` ; S7b pour `unconfirmed` ; propriété sur toutes les combinaisons d’entrées : S7 n’est jamais produit quand `writtenFileFreshness != .fresh` ; tous les autres statuts inchangés par rapport à `NoteCompactStatusTests` ; `needsAttention` vrai pour la liste de [contracts/note.md](contracts/note.md) et faux pour les statuts calmes.
- [x] T025 [P] [US4] Écrire `Tests/MediaHubCullingTests/InspectorNoteMenuTests.swift` (C-32, C-33, C-36, C-37, C-41) : entrées, ordre et conditions pour photo seule ; groupe et couple : « Sans note » et « Reprendre la note du fichier » (si `canReleaseGroupNote`), aucune action d’écriture de fichier ; menu **absent** quand aucune entrée (FR-034) ; marque d’attention du menu ; ouvrir le menu n’appelle ni `writeSelectedFileRating` ni `restoreSelectedFileRating` ni `activateNotesWriting` (compteurs) et ne change aucun fichier.
- [x] T026 [P] [US4] Écrire `Tests/MediaHubCullingTests/InspectorNoteGroupTests.swift` (C-31, C-35, C-38, C-39, C-42) : étoiles : clic sur 3 puis sur 1 donne 1, reclic donne sans note ; parité avec `ThumbnailStarClick` ; état mixte sans étoile pleine ni fraction ; statut de groupe `GroupRatingSummary` ; couple dont un membre est écrit : bilan par fichier sous le statut (« JPEG écrit · DNG : dans Culling uniquement »), jamais « DNG écrit » ni succès global.
- [x] T027 [US4] Dans `Sources/MediaHubCulling/NoteCompactPresentation.swift`, ajouter `writtenFileFreshness` à `NoteCompactInput` (défaut `.fresh`), les ids `writtenFileChanged` et `writtenFileUnconfirmed`, et `needsAttention` à `NoteCompactStatusLine` ; la branche `.verified` suit [contracts/note.md](contracts/note.md). Dans `Sources/MediaHubCulling/MediaHubCullingApp.swift`, renseigner `writtenFileFreshness` depuis `FileWriteCopy.freshness` avec la taille et la date de la photo déjà en mémoire. Aucune lecture de fichier.
- [x] T028 [US4] Dans `Sources/MediaHubCulling/DecisionCommandBar.swift` (`DecisionRatingRow`) : teinte et icône d’attention du statut, point d’attention du menu, menu masqué sans entrée (FR-034), rapport d’écriture de couple associé à la catégorie note (`memberWriteReportCategory`, FR-033) et affiché par fichier, utilisation de la ligne compacte pour groupe et couple avec le menu de C-36 et C-37, `memberWriteReport` sous le statut.
- [x] T029 [US4] Dans `Sources/MediaHubCulling/GroupActionPanel.swift`, retirer la légende de note, « Sans note » et « Reprendre la note du fichier » (désormais dans le menu) ; conserver `GroupActionText`, `GroupRatingSummary` et `rateGroup`. Le menu d’ajout à une collection est traité en T033.
- [x] T030 [US4] Adapter les tests de note dont l’assertion porte sur la disposition : `NoteCompactLayoutTests`, `NoteCompactSnapshotTests`, `RatingGroupTests`, `RatingLayoutTests` ; `NoteCompactStatusTests`, `NoteCompactMenuTests`, `NoteCompactStarTests`, `InspectorRatingClickTests`, `NotesWriteActivationTests` doivent passer **sans modification** ; noter dans `adaptations.md`. Lancer `swift test --filter 'Note|Rating|Inspector'`.

---

## Phase 7: User Story 5 - Quatre sections compactes, dans l’ordre (Priority: P2)

**Goal**: Mots-clés, Collections, Personnes, Détails techniques ; « + » de Collections en sélection multiple.

**Independent Test**: les quatre en-têtes dans l’ordre, deux sections ouvertes à travers trois changements de photo, « + » de Personnes absent.

- [x] T031 [P] [US5] Écrire `Tests/MediaHubCullingTests/InspectorSectionOrderTests.swift` (C-50 à C-59) : ordre ; « + » des mots-clés et des collections ne déplie pas ; Personnes sans « + » ; plusieurs sections ouvertes conservées à travers trois changements de photo, un changement de tri et une sélection vide ; Détails techniques : « Détails du calcul », actions de lecture, « Annuler la lecture » aux mêmes conditions ; zéro non affiché quand la lecture est à venir.
- [x] T032 [P] [US5] Écrire `Tests/MediaHubCullingTests/InspectorGroupCollectionsTests.swift` (C-53) : en sélection multiple, la ligne Collections a un « + » dont le menu est « Ajouter la sélection à une collection… » avec le même effet que `GroupCollectionModel` (`GroupCollectionModelTests` passe sans modification), pas de compteur, phrase « Sélectionnez une seule photo pour la retirer d’une collection. » une fois dépliée, aucun retrait groupé.
- [x] T033 [US5] Dans `Sources/MediaHubCulling/PhotoPreview.swift`, réordonner les sections ; dans `Sources/MediaHubCulling/CollectionMembershipPanel.swift`, ajouter la variante de groupe ; dans `Sources/MediaHubCulling/GroupActionPanel.swift`, retirer le menu `group-add-menu` ; ne pas modifier `KeywordPanel.swift` ni `PersonPanel.swift`.
- [x] T034 [US5] Adapter les tests dont l’assertion porte sur l’ordre ou sur la position : `InspectorLayoutTests`, `InspectorSnapshotTests` ; `InspectorFoldTests`, `KeywordPanelTests`, `KeywordLayoutTests`, `ManualCollectionLayoutTests`, `PeopleLayoutTests`, `TechnicalReadingLayoutTests` doivent passer sans modification ; noter dans `adaptations.md`.

---

## Phase 8: User Story 6 - Avance automatique visible, réglages à la demande (Priority: P2)

**Goal**: pied de panneau, interrupteur, feuille « Réglages de l’inspecteur ».

**Independent Test**: activer « Avance automatique », décider : photo suivante ; ouvrir Réglages : « Calculer à la sélection » avec sa valeur ; clic sur l’interrupteur puis P : la grille répond.

- [x] T035 [P] [US6] Écrire `Tests/MediaHubCullingTests/InspectorFooterTests.swift` (C-29, C-60, C-62) : interrupteur visible sans défilement avec trois sections ouvertes ; il lit et écrit `advanceAfterDecision` (clé inchangée, valeur d’avant conservée à la création) ; inactif en comparaison (`CompareText.advanceDisabled`) et en sélection multiple (`GroupActionText.noAdvance`) ; aide = `advanceHelp` selon la même priorité ; le titre « Options » n’existe plus ; en fenêtre basse (moins de 120 pt de contenu visible) le pied défile avec le contenu ; `DecisionShortcutTests` (avance) passe sans modification.
- [x] T036 [P] [US6] Écrire `Tests/MediaHubCullingTests/InspectorFooterFocusTests.swift` ([contracts/focus.md](contracts/focus.md), F3, F4, F5, F10, pour **toutes** les commandes : décision, gomme, étoiles, menus, interrupteur, Réglages) : avec des clics de souris synthétiques (`sendEvent`, comme `InspectorRatingClickTests`), après un clic sur l’interrupteur puis sur « Réglages », la grille est de nouveau le premier répondeur et P, R, X agissent ; l’activation au clavier garde le focus visible. Aucun repli `focusable(false)` : ce qui ne peut pas être établi hors écran est noté comme réserve pour `verification.md` ([research.md](research.md), § 11).
- [x] T037 [P] [US6] Écrire `Tests/MediaHubCullingTests/InspectorSettingsTests.swift` (C-61, C-63) : la feuille s’ouvre depuis « Réglages de l’inspecteur », contient « Calculer à la sélection » avec sa valeur et son aide, change `automaticTechnicalReading` (clé inchangée, `TechnicalAutomaticAppTests` passe sans modification) ; Échap la ferme et le focus revient à « Réglages » ; l’ouvrir n’écrit rien.
- [x] T038 [US6] Créer `Sources/MediaHubCulling/InspectorFooter.swift` : interrupteur en `.switch` (reprend `DecisionAdvanceToggle`, ses inhibitions et son aide), « Réglages » 32 × 32 pt, feuille de réglages (reprend `TechnicalAutomaticToggle`). Retirer `PreviewOptions` et le titre « Options ». Dépend de T036 pour le focus.
- [x] T039 [US6] Dans `Sources/MediaHubCulling/PhotoPreview.swift`, placer le pied hors du `ScrollView`, avec repli (défilant) sous 120 pt de contenu visible ; retirer `DecisionAdvanceToggle` de `Sources/MediaHubCulling/DecisionPanel.swift`.
- [x] T040 [US6] Adapter les tests dont l’assertion porte sur « Options » ou sur la position des cases (`TechnicalReadingLayoutTests`, `TechnicalAutomaticAppTests` pour l’emplacement seulement) ; noter dans `adaptations.md`.

---

## Phase 9: User Story 7 - Tous les états, sans commande inaccessible (Priority: P2)

**Goal**: états définis, accessibilité, clavier, cibles, hauteur.

**Independent Test**: pour chaque état de [contracts/etats.md](contracts/etats.md), rendu hors écran à 340 pt sans chevauchement ni débordement.

- [x] T041 [P] [US7] Écrire `Tests/MediaHubCullingTests/InspectorStatesTests.swift` (E01 à E44) : pour chaque état, les commandes attendues de [contracts/etats.md](contracts/etats.md) sont présentes ; aucune ne dépasse la colonne ; la largeur de la colonne et de la fenêtre ne varie pas ; E01 : colonne absente sans espace réservé ; E42 : fenêtre 1 020 × 640, tout atteignable ; E44 : nom de 120 caractères et mot-clé très long.
- [x] T042 [P] [US7] Écrire `Tests/MediaHubCullingTests/InspectorAccessibilityTests.swift` : libellés et valeurs de [contracts/accessibilite.md](contracts/accessibilite.md) pour chaque icône sans texte, dont « Retirer la décision », « Options de la note » et « Réglages de l’inspecteur ».
- [x] T043 [P] [US7] Écrire `Tests/MediaHubCullingTests/InspectorFocusTests.swift` : liste atteignable par Tab, décisions, étoiles et gomme comprises ([contracts/accessibilite.md](contracts/accessibilite.md), [contracts/focus.md](contracts/focus.md)) ; raccourcis de la grille inchangés ; ordre de tabulation ; focus cuivre visible ; Échap ferme l’élément le plus intérieur et rend le focus à son déclencheur ; Échap ne change ni la sélection ni l’inspecteur.
- [x] T044 [P] [US7] Écrire `Tests/MediaHubCullingTests/InspectorTargetSizeTests.swift` (SC-008) : aucune cible interactive de l’inspecteur sous 28 × 28 pt ; boutons de décision ≥ 36 pt ; segments ≥ 32 pt ; aucune cible plus petite que celle relevée avant la slice (tailles consignées dans `baseline.md` par T002).
- [x] T045 [US7] Écrire `Tests/MediaHubCullingTests/InspectorHeightBudgetTests.swift` (SC-001) avec le budget fixé en T002, **mesuré à largeur, sélection, contenu et état de dépliage identiques**, alerte de conflit visible, et sans masquer d’alerte : photo seule sections fermées au moins 30 % plus basse que la référence ; le test échoue si la hauteur est obtenue en dessous des tailles minimales de T044.
- [x] T046 [US7] Corriger ce que T041 à T045 révèlent dans `InspectorHeader.swift`, `InspectorFooter.swift`, `DecisionCommandBar.swift`, `PhotoPreview.swift` (libellés, focus, cadres, repli). Pas de nouvelle fonction. Lancer `swift test --filter Inspector`.

---

## Phase 10: User Story 8 - Essais et captures des états (Priority: P3)

**Goal**: non-écriture démontrée, captures opt-in, essais distingués.

- [x] T047 [P] [US8] Écrire `Tests/MediaHubCullingTests/InspectorNoWriteTests.swift` (FR-030, SC-006) : consulter JPEG puis DNG puis JPEG, déplier « 2 fichiers » et chaque section, ouvrir le menu de l’en-tête, le menu de la note, ⓘ, la feuille Réglages et le sélecteur de mots-clés sans rien choisir : `snapshotOfFolder()` et `catalogRowCounts()` identiques avant et après.
- [x] T048 [P] [US8] Étendre `Tests/MediaHubCullingTests/InspectorSnapshotTests.swift` : pour chaque état de [contracts/etats.md](contracts/etats.md) disponible avec les fixtures, écrire une capture sous `CULLING_INSPECTOR_SNAPSHOT` ; sans la variable, le test saute. Lancer avec `CULLING_INSPECTOR_SNAPSHOT=specs/040-inspecteur-droit-simplifie/captures/apres`. Ne pas conserver de capture contenant des données personnelles.

---

## Phase 11: Polish

- [x] T049 Ajouter dans `Tests/README.md`, au tableau des suites, les lignes des nouvelles suites (`Inspector*Tests`, `FileWriteFreshnessTests`, `InspectorTestHost`) avec ce qu’elles prouvent et ce qu’elles ne prouvent pas (pas d’essai réel, pas de VoiceOver).
- [x] T050 Lancer les suites ciblées de chaque phase une dernière fois, puis la liste des suites existantes citées « sans modification » ; si l’une échoue, corriger le code, **pas** l’assertion.
- [x] T051 Une seule passe : `swift build` puis `swift test`. Consigner le nombre de tests, d’ignorés et d’échecs ; ne pas relancer la campagne complète à chaque correction.
- [ ] T052 Exécuter [quickstart.md](quickstart.md) dans la vraie fenêtre sur un dossier temporaire et consigner le résultat dans `specs/040-inspecteur-droit-simplifie/verification.md`, séparément des tests automatisés ; y lister comme **non vérifié** : VoiceOver, Voice Control, vrais DNG, thèmes et contraste réels, texte très agrandi réel, vraie photothèque.
- [x] T053 Dans `verification.md` : tableau `C-xx` → test(s) (SC-004, aucune ligne sans assertion) ; liste des tests adaptés avec ancienne et nouvelle assertion (reprendre `adaptations.md`) ; réserve de focus de T036 le cas échéant ; hauteur avant et après (`baseline.md`). Mettre à jour la ligne de la slice 040 de `specs/README.md` et l’entête de `docs/README.md` (statut, nombre de tests, réserves).
- [x] T054 Contrôle final : `git status` ne liste aucune modification dans `Scripts/`, `Package.swift`, `Sources/CullingCore/`, `Sources/CullingMedia/`, `Theme.swift` ; aucune installation dans `/Applications`. **Freeze 2026-12-08** : commit local `feat: simplifier et compacter l'inspecteur droit` (slice entière, hors `Maquette/decision.png`) ; aucun push. Supprimer `baseline.md` et les captures seulement si la personne le demande.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)** : aucune dépendance. T002 avant tout changement de code (T011).
- **Foundational (Phase 2)** : après Setup ; bloque toutes les histoires.
- **US1 (Phase 3)** : après Phase 2. Premier jalon livrable (MVP).
- **US2 (Phase 4)** : après US1 (`InspectorHeader.swift`, `PhotoPreview.swift`).
- **US3 (Phase 5)** : après Phase 2 ; ses tests sont indépendants de US1 et US2. Son code touche `DecisionCommandBar.swift` : avant US4.
- **US4 (Phase 6)** : après US3 (même fichier) et T007.
- **US5 (Phase 7)** : après US1 (`PhotoPreview.swift`) ; après US4 pour `GroupActionPanel.swift`.
- **US6 (Phase 8)** : après US1 et US3 (`DecisionPanel.swift`).
- **US7 (Phase 9)** : après US1 à US6.
- **US8 (Phase 10)** : tests après US2 et US6 ; captures après US7.
- **Polish (Phase 11)** : après toutes les phases voulues.

### Dans une histoire

Tests d’abord et en échec, puis valeur pure ou vue, puis intégration dans `PhotoPreview.swift`, puis adaptation des tests existants.

### Parallel Opportunities

- T003 et T004 ; T005 à T008 (fichiers distincts).
- Tous les tests [P] d’une même phase.
- US3 (tests T019 et T020) peut être écrite pendant US1.

### Parallel Example: Phase 2

```text
T005 InspectorModelsTests + InspectorModels.swift
T006 InspectorFoldTests (cas nouveaux) + InspectorFold.swift
T007 FileWriteFreshnessTests + FileWriteCopy.freshness
T008 InspectorTestHost.swift
```

## Implementation Strategy

### MVP (US1 seule)

Phases 1 et 2, puis US1 : le nom une fois, l’aperçu de 300 × 184 pt, la ligne compacte et l’agrandissement. Mesurer la hauteur ; valider dans la vraie fenêtre avant de continuer.

### Incrément

US2 (couple) → US3 (décision) → US4 (note) → US5 (sections) → US6 (pied et réglages) → US7 (états) → US8 (essais). Chaque histoire se valide seule par son « Independent Test » ; les tâches d’adaptation de tests sont consignées au fil de l’eau.

### Notes

- 54 tâches : Setup 4, Foundational 4, US1 5, US2 5, US3 5, US4 7, US5 4, US6 6, US7 6, US8 2, Polish 6.
- Aucune tâche n’installe l’application, ne touche `Scripts/`, ne lit une photothèque personnelle ou ne commite.
- Ce qui n’est pas vérifié par les tests automatisés : rendu réel de la fenêtre, VoiceOver, vrais DNG ([quickstart.md](quickstart.md), « Non vérifié »).

## Écarts de réalisation par rapport aux noms de tâches

- Les suites de tests prévues par T010, T014, T015, T036, T037 ont été regroupées : `InspectorPreviewTests` et `InspectorCoupleHeaderTests` et `InspectorMemberPickerTests` → `InspectorHeaderTests` ; `InspectorFooterFocusTests` → `InspectorFocusTests` ; `InspectorSettingsTests` → `InspectorFooterTests` ; `InspectorDecisionLayoutTests` → `InspectorDecisionTests` ; `InspectorGroupCollectionsTests` est dans le fichier `InspectorSectionOrderTests.swift`.
- T048 est réalisé par `InspectorComparisonSnapshotTests` (mêmes états avant et après) ; `InspectorSnapshotTests` n'est pas étendu.
- T051 : la passe complète a deux écarts d'environnement présents aussi au dernier commit (`ViewerModelTests.testSpaceIsRefusedUnderTheSameGuardAsTheDecisions` échoue ; `IndexingResponsivenessTests` se bloque en passe complète et a été exclue, elle réussit seule). Voir verification.md § 8.
- T052 reste **ouverte** : aucun essai réel dans la vraie fenêtre, aucun VoiceOver.
