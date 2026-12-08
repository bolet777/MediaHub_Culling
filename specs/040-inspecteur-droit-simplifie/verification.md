# Vérification : inspecteur droit simplifié (slice 040)

**État au 2026-12-08 : clôturée, avec réserves.** Commit local unique `feat: simplifier et compacter l'inspecteur droit` ; **aucun push**, **aucune installation** dans `/Applications`. Parcours réel (T052), VoiceOver, Tab réel et vraie fenêtre pour l’alignement des « + » restent **non faits**. Aucun fichier de `Scripts/`, `Package.swift`, `Sources/CullingCore/`, `Sources/CullingMedia/`, `Theme.swift` n'est modifié. Aucune photothèque personnelle : tous les essais utilisent des dossiers, catalogues et préférences temporaires.

## 1. Ce qui est prouvé, et par quoi

Trois sortes de preuves sont distinguées partout dans ce document :

| Sorte | Ce que c'est | Ce que ça ne prouve pas |
|---|---|---|
| **Hors écran** | `NSWindow` + `NSHostingView` jamais affichée, mesures de cadres, valeurs accessibles lues sur des repères de disposition | l'apparence réelle, la netteté, le défilement réel, l'ordre réel de Tab |
| **Événement synthétique** | clic fabriqué avec `window.sendEvent`, appel direct de l'enrobage qu'appelle une commande | un vrai geste, un menu ou une feuille système ouverts, un interrupteur système (`NSSwitch`) cliqué |
| **Essai réel** | vraie fenêtre, vrai clavier, VoiceOver | **aucun n'a été fait** (§ 6) |

## 2. Résultats automatisés

Voir § 7 pour le décompte de la dernière passe complète. Suites nouvelles de la slice (80 tests ciblés avec leurs voisines `Inspector*`, 3 sautés par construction : les variables d'environnement des captures ne sont pas posées) :

`InspectorModelsTests`, `FileWriteFreshnessTests`, `InspectorNoteStatusTests`, `InspectorHeaderTests`, `InspectorDecisionTests`, `InspectorNoteMenuTests` (+ `InspectorNoteMenuViewTests`), `InspectorNoteGroupTests`, `InspectorSectionOrderTests` (+ `InspectorGroupCollectionsTests`), `InspectorFooterTests`, `InspectorFocusTests`, `InspectorAccessibilityTests`, `InspectorTargetSizeTests`, `InspectorHeightBudgetTests`, `InspectorNoWriteTests`, `InspectorStatesTests`, `InspectorComparisonSnapshotTests`, `InspectorColumnAlignmentTests`. Support : `InspectorTestHost`, `InspectorComparisonBench`. Détail de ce que chacune prouve : [Tests/README.md](../../Tests/README.md).

## 3. Mesures avant / après (identiques en largeur, sélection, contenu et état de dépliage)

Banc : le même (`InspectorComparisonBench`) avant et après, dossier temporaire, sections fermées, sans décision, note vide. Hauteur idéale = bas du pied − haut de l'aperçu (cadres des repères `preview-effective-state` et `inspector-footer`), recoupée par le dernier pixel non-fond d'une capture. Fichiers : [mesures-avant.txt](mesures-avant.txt), [mesures-apres.txt](mesures-apres.txt).

| État | Largeur | Avant | Après | Écart |
|---|---|---|---|---|
| Photo seule (portrait) | 340 pt | 749 pt | 632 pt | **−15,6 %** |
| Photo seule (paysage) | 340 pt | 749 pt | 632 pt | −15,6 % |
| Couple groupé | 340 pt | 900 pt | 696 pt | −22,7 % |
| Sélection de trois photos | 340 pt | 932 pt | 645 pt | −30,8 % |
| Conflit de note | 340 pt | 749 pt | 632 pt | −15,6 % |
| Panneau étroit, photo seule | 280 pt | 780 pt | 620,5 pt | −20,5 % |
| Panneau étroit, couple | 280 pt | 929 pt | 682,5 pt | −26,5 % |

**Réserve principale : l'objectif de −30 % (524 pt) pour la photo seule n'est pas atteint** : −15,6 % mesuré. Il n'a pas été forcé : l'alerte de conflit reste affichée (même hauteur que sans conflit : le statut tient dans la ligne existante), aucune police n'est réduite, aucune cible n'est descendue sous son minimum. Le test `InspectorHeightBudgetTests` n'exige donc que −12 % (≤ 0,88 × 749 pt) et le dit. L'écart restant tient à la boîte d'aperçu de 300 × 184 pt (mise à l'échelle pour 280 pt), aux quatre lignes de section, au pied et aux marges ; les réduire davantage demanderait de retirer de l'information ou de réduire une cible. Cette conclusion est une **mesure hors écran**, non confirmée dans la vraie fenêtre. Le −30,8 % de la sélection multiple n'est pas à mettre au crédit de la slice seule : la ligne « Photo principale · N photos » fusionne deux textes et les commandes de note de groupe passent dans le menu « Options de la note » ; les mêmes commandes y restent accessibles.

Cibles (hors écran) :

| Commande | Avant | Après | Minimum visé |
|---|---|---|---|
| Boutons Conserver / À revoir / Rejeter | 95 × 76 | 95 × 36 | ≥ 36 pt de haut |
| Sans décision | 102 × 23 | gomme 32 × 32 | ≥ 28 × 28 |
| Étoiles | 21 × 23 | 28 × 28 | ≥ 28 × 28 |
| Menu de la note | 32 × 32 | 32 × 32 | inchangé |
| Avance automatique | case 279 × 16 | interrupteur 174 × 20 | ≥ 20 pt de haut |
| Réglages | (case « Calculer à la sélection » 146 × 16) | commande ≥ 28 × 28 (assertion de `InspectorTargetSizeTests`), case dans la feuille | ≥ 28 × 28 |

Captures comparables dans [captures/avant](captures/avant) et [captures/apres](captures/apres) (photo seule, paysage, couple, sélection multiple, conflit, panneau étroit photo seule et couple). Ce sont des **captures hors écran** d'un dossier temporaire fictif.

## 4. Correspondance des commandes

Le contrat [correspondance.md](contracts/correspondance.md) contient **59 lignes `C-xx`** (C-01 à C-16, C-20 à C-29, C-30 à C-43, C-50 à C-63, plus C-70 à C-72 et C-80, C-81 hors tableau principal), pas 80 : le chiffre « 80 » de la demande ne correspond à aucun inventaire du dépôt. Chaque ligne a un test ou, à défaut, une réserve nommée. Aucune commande n'est supprimée sans équivalent.

| ID | Preuve | Sorte |
|---|---|---|
| C-01, C-02, C-03 | `InspectorHeaderTests.testPhotoAloneNamesThePhotoOnceWithACompactInfoLine`, `testPreviewBoxKeepsItsProportionAtEveryWidth` | hors écran |
| C-04 | `InspectorVisibilityTests`, `InspectorStatesTests.testAnUnreadableFileIsSaidInWordsAndKeepsItsDecisionCommands` | hors écran |
| C-05, C-06 | `InspectorHeaderTests.testMultiSelectionHasASubtitleAndNoSecondTitle`, `InspectorModelsTests.testGroupSubtitle` | hors écran |
| C-07 | `InspectorHeaderTests.testEnlargeButtonOpensTheViewerFromTheSelectedPhoto` (ouverture existante, `ViewerControllerTests` inchangée) | synthétique |
| C-08 | `InspectorModelsTests.testInfoLineAndAvailabilityNeverSayPresent` (message du modèle) ; **la vue `couple-missing` n'a pas de test propre** | modèle seulement |
| C-09, C-16 | `InspectorHeaderTests.testCoupleShowsOneNameABadgeAndFoldedFileDetails` | hors écran |
| C-10, C-11, C-12 | `InspectorHeaderTests.testMemberPickerChangesTheConsultedFileNeverTheTargetNorTheFiles`, `InspectorModelsTests.testMemberPickerValue`, `CapturePairConsultationTests` | synthétique |
| C-13, C-14 | `InspectorHeaderTests.testSeparatedCoupleOffersToRegroupFromTheHeaderMenu`, `InspectorModelsTests.testHeaderMenuLabelsAndEmptyMenu` (menu non ouvert) | hors écran |
| C-15, C-42 | `InspectorNoteGroupTests.testCoupleReportStaysTiedToTheNoteAndToEachFile`, `CapturePairWriteReportTests`, `FileWriteFreshnessTests` | hors écran |
| C-20 à C-25 | `InspectorDecisionTests` (4 tests), `DecisionPresentationTests` (adaptée), `DecisionAccessibilityTests`, `DecisionCommandBronzeTests` | synthétique |
| C-26 | `InspectorDecisionTests.testDifferingDecisionsSelectNothingAndUniformOnesSelectOne` | hors écran |
| C-27 | **aucun test de la vue `PickNoticeView`** : le code est inchangé et placé sous les boutons ; non éprouvé par cette slice | réserve |
| C-28 | `DecisionShortcutTests`, `GroupShortcutTests`, `InspectorFocusTests.testGridShortcutsStayGuardedByTheGridBeingFirstResponder` | modèle |
| C-29, C-60 | `InspectorFooterTests.testAdvanceSwitchReadsAndWritesTheExistingPreference`, `testAdvanceSwitchIsInactiveForASelectionOfSeveralPhotos`, `DecisionSelectionTests` (inchangée) | appel de l'enrobage |
| C-30, C-31 | `InspectorNoteGroupTests.testStarClickRulesMatchTheGridThumbnails`, `testClickingThreeThenOneThenOneAgainEndsWithoutANote`, `InspectorRatingClickTests` (adaptée), `NoteCompactStarTests` | synthétique |
| C-32, C-33, C-36, C-37, C-41 | `InspectorNoteMenuTests` (4 tests + vue), `NoteCompactMenuTests` ; **le menu système n'est jamais ouvert** | hors écran |
| C-34, C-43 | `InspectorNoteStatusTests` (6 tests), `NoteCompactStatusTests` | modèle |
| C-35, C-40 | `NoteCompactStatusTests` (le détail ⓘ et la carte de différence sont des textes du modèle) ; pas de test de vue du bouton ⓘ | modèle |
| C-38, C-39 | `InspectorNoteGroupTests.testMixedSelectionIsOnePhraseWithNoFilledStar`, `RatingGroupTests` (adaptée) | hors écran |
| C-50, C-51 | `InspectorSectionOrderTests`, `KeywordPanelTests`, `KeywordLayoutTests` | hors écran |
| C-52, C-53 | `InspectorSectionOrderTests`, `InspectorGroupCollectionsTests.testGroupHasAnAddMenuNoCounterAndNoGroupRemoval`, `GroupCollectionModelTests` | hors écran |
| C-54 | `InspectorSectionOrderTests`, `PeopleLayoutTests` | hors écran |
| C-55, C-56, C-57 | `InspectorFoldTests` (adaptée), `TechnicalReadingLayoutTests`, `TechnicalReadingAppTests` ; le calcul lui-même n'est pas touché | hors écran |
| C-58 | `InspectorFoldTests`, `InspectorModelsTests.testFoldKeepsFileDetailsAcrossPhotos`, `InspectorSectionOrderTests.testOpenSectionsSurviveThreePhotoChangesAndAnEmptySelection` | hors écran |
| C-59 | `InspectorSectionOrderTests.testSectionsAreInTheRequestedOrderTopToBottom`, `InspectorLayoutTests` (adaptée) | hors écran |
| C-61, C-63 | `InspectorFooterTests.testOpeningSettingsWritesNothingAndChangesNoPreference`, `InspectorVisibilityTests` (adaptée), `TechnicalAutomaticAppTests` | appel de l'enrobage |
| C-62 | absence du titre « Options » : `InspectorFooterTests`, `InspectorLayoutTests` | hors écran |
| C-70, C-71, C-72 | `InspectorVisibilityTests`, `InspectorFooterTests.testVeryLowWindowLetsTheFooterScrollWithTheContent`, marqueur `preview-effective-state` conservé | hors écran |
| C-80, C-81 | hors inspecteur, code inchangé | — |

## 5. Corrections de statuts trompeurs (FR-016, FR-033)

- « Écrite dans le fichier » n'est produit que si l'écriture est vérifiée, concordante, sans conflit **et** que la taille et la date du fichier connues n'ont pas changé depuis (`FileWriteCopy.freshness`). Sinon : « Fichier modifié depuis l'écriture » ou « État du fichier non confirmé ». Conflits, échecs et actions nécessaires restent visibles ; la liste des statuts d'attention est exactement celle du contrat (`InspectorNoteStatusTests`).
- Le bilan par fichier d'un couple (`memberWriteReport`) reçoit une catégorie de présentation (`.note`) ; il n'est montré que sous la note du couple concerné, jamais après une décision ou une opération de mots-clés, et « JPEG écrit » exige la même fraîcheur que le statut.
- Aucune règle d'écriture ni de synchronisation, aucun format, aucune table n'est touché : `InspectorNoWriteTests` compare octets, dates et lignes des tables d'écriture avant/après consultation, dépliages, ouverture de Réglages et changements de sélection.

## 6. Focus, clavier, VoiceOver : ce qui est prouvé et ce qui reste ouvert

Règle réalisée ([contracts/focus.md](contracts/focus.md)) : un **clic** sur une décision, une gomme, une étoile, un réglage rend le clavier à la grille ; une **activation au clavier** (Espace, Retour, VoiceOver) laisse le focus sur la commande, sauf si la photo change (avance automatique) : la commande est alors recréée et la grille reprend le clavier. Les raccourcis de la grille ne sont actifs que si la grille est le premier répondeur (garde inchangée).

Prouvé hors écran / synthétiquement : chaque commande de la photo seule et du couple a un libellé et une valeur accessibles et est focalisable (`InspectorFocusTests`, `InspectorAccessibilityTests`) ; chaque étoile est un seul arrêt de Tab ; cibles ≥ 28 pt (`InspectorTargetSizeTests`) ; l'activation « clavier » est **simulée** en remplaçant `activationIsPointer`.

**Essais réels non réalisés (restent ouverts, explicitement) :**

1. VoiceOver : lecture des libellés et valeurs, navigation dans la boîte d'aperçu, le sélecteur, les menus.
2. Contrôle vocal.
3. Accès complet au clavier : Tab réel entre la grille et l'inspecteur dans les deux sens.
4. Retour du focus après Échap sur un menu, un popover ou la feuille Réglages (F7 à F9).
5. Contenu réel des menus « … » (en-tête, note) et de la feuille Réglages : seuls leur présence, leur condition et leurs entrées modélisées sont vérifiées, jamais le menu système ouvert.
6. Clic réel sur l'interrupteur système : un clic synthétique sur un `NSSwitch` bloque le processus de test (boucle de suivi imbriquée) ; l'enrobage qu'appelle l'interrupteur est testé à sa place.
7. Copie d'un vrai DNG, d'un vrai couple et d'une vraie photothèque (la slice 039 a les mêmes réserves).
8. Parcours [quickstart.md](quickstart.md) dans la vraie fenêtre (T052) : **non fait**.
9. Apparence réelle (thème, mode sombre, taille de texte agrandie) : seules les captures hors écran existent.

## 7. Tests adaptés

Les 13 assertions adaptées (ancienne règle, nouvelle règle, raison) sont dans [adaptations.md](adaptations.md). Aucune n'est affaiblie ; chacune suit une règle qui change par contrat. Un test existant a été **conservé tel quel** alors que j'avais d'abord modifié le comportement qu'il vérifie : `DecisionSelectionTests.testChangingTheOptionHandsTheKeyboardBackToTheGrid` (l'option rend le clavier à la grille) a échoué à la passe complète ; c'est le code (`setAdvanceAfterDecision` et `setAutomaticTechnicalReading` rendent le focus à la grille sauf activation au clavier depuis l'inspecteur) qui a été corrigé, pas l'assertion.

Réserves de méthode :

- Le mécanisme d'attente du banc a changé après la prise des mesures « avant » (il ne patiente plus 20 s sans fenêtre montée). Les hauteurs ne dépendent pas de cette attente.
- `InspectorSnapshotTests` n'est pas étendu (T048) : `InspectorComparisonSnapshotTests` le remplace pour les captures avant/après.

## 8. Passe complète (T051)

`swift build` : réussi, sans avertissement nouveau lié à la slice. `swift test` complet, à la fin de la réalisation :

| Cible | Tests | Sautés | Échecs |
|---|---|---|---|
| `MediaHubCullingTests` (hors `IndexingResponsivenessTests`, voir ci-dessous) | 873 | 15 | **1** (préexistant) |
| `IndexingResponsivenessTests`, lancée seule | 4 | 0 | 0 |
| `CullingMediaTests` | 596 | 46 | 0 |
| `CullingCoreTests` | 418 | 0 | 0 |

**Deux problèmes de cet environnement, présents aussi sur le dépôt non modifié** (vérifiés en lançant les mêmes tests dans un second arbre de travail au dernier commit `ed19a79`, supprimé ensuite) et qui ne viennent donc pas de la slice :

1. `ViewerModelTests.testSpaceIsRefusedUnderTheSameGuardAsTheDecisions` échoue (ligne 203 : après la feuille, Espace n'ouvre pas la vue agrandie). Elle échoue de la même façon au dernier commit.
2. `IndexingResponsivenessTests` reste bloquée dans une passe complète (processus inactif, attente d'une expectation) et ne revient pas ; elle réussit seule (4 tests, 0,5 s). Même blocage au dernier commit. La passe finale l'a donc exclue (`--skip IndexingResponsivenessTests`) ; cette exclusion est une réserve, pas une preuve que la passe complète ordinaire est verte.

Les suites `Inspector*` lancées ensemble : 80 tests, 3 sautés, 0 échec ; `DecisionSelectionTests`, `InspectorFocusTests`, `InspectorFooterTests`, `GroupUndoTests` : 43 tests, 0 échec après la correction du § 7. Aucun nombre de tests n'est comparé à celui de la slice 039 (1 818) : l'environnement, les sautés et l'exclusion ci-dessus rendent la comparaison trompeuse.

## 8 bis. Compteurs après le titre, « + » au bord droit (2026-12-08)

D'après `Maquette/decision.png`, `InspectorLine` (`InspectorSection.swift`) place le compteur gris existant **juste après le titre** (espacement de 6 pt : « Collections 0 », « Personnes 0 »), laisse une colonne centrale flexible pour le résumé (pastilles, avertissement, statut) et réserve à droite une colonne fixe de 28 pt pour le « + », **même pour une section qui n'en a pas** : les « + » restent alignés et contre la marge droite, la zone cliquable (28 × 28 pt) est inchangée. Cause du désalignement d'origine : une ligne au résumé vide ne s'étendait pas ; elle occupe maintenant toute la largeur. Le fond vide de la colonne centrale déplie la section (comme l'ancienne zone large du titre) ; il n'est pas annoncé, le bouton du titre reste la commande accessible. Aucun calcul, aucun compteur ajouté : **Mots-clés n'a pas de compteur** (la maquette en montre un ; cette demande ne le prévoyait pas et il demanderait un calcul).

Preuve : `InspectorColumnAlignmentTests` (5 tests) et captures hors écran relues (fermées avec pastilles, ouvertes, 340 et 280 pt, fichier de nom très long). 35 tests de disposition voisins (`InspectorLayoutTests`, `InspectorFoldTests`, `InspectorSectionOrderTests`, `InspectorVisibilityTests`, `InspectorTargetSizeTests`, `InspectorStatesTests`, `InspectorAccessibilityTests`, `InspectorFocusTests`, `InspectorHeightBudgetTests`…) : 0 échec, aucune assertion adaptée. Hauteurs mesurées identiques à `mesures-apres.txt`. **Contrôle ciblé au freeze (2026-12-08)** : `InspectorColumnAlignmentTests` + `InspectorSectionOrderTests.testSectionsAreInTheRequestedOrderTopToBottom` — 8 tests, 1 ignoré, 0 échec. La suite complète n'a pas été relancée pour ces changements. Non vérifié : clic réel sur le « + » des collections (menu système), vraie fenêtre, VoiceOver.

## 8 ter. « + » communs (2026-12-08)

Le « + » de Mots-clés (bouton) et celui de Collections (menu avec le style bordé du système, qui dessinait un symbole plus pâle et décalé) passent par la même présentation : `InspectorPlusLabel` (cible 28 × 28 pt, symbole gras de 12 pt, même couleur), `InspectorPlusButton` et `InspectorPlusMenu` (style du menu neutralisé), sans décalage propre à une section. Actions, libellés accessibles, identifiants et zones cliquables inchangés ; le « + » ne déplie pas la section. Preuve : `testPlusGlyphsAreRenderedIdenticallyInTheSameColumn` mesure les pixels rendus (centre à 0,1 pt, taille, épaisseur, cadres identiques) fermées et ouvertes, à 340 et 280 pt ; captures relues. Avant la correction, le rendu hors écran donnait un centre décalé de 0,3 pt, un symbole de 21 contre 20 px et une teinte plus pâle (222 contre 237). Le décalage plus net de la vraie fenêtre n'a pas été reproduit hors écran : **à confirmer dans la vraie fenêtre**. Suite complète non relancée.

## 9. Garde-fous

Périmètre du commit de clôture : `Sources/MediaHubCulling/` (11 fichiers : 8 modifiés, 3 créés), `Tests/MediaHubCullingTests/` (5 adaptés, 19 créés), `Tests/README.md`, `specs/README.md`, `docs/README.md`, `specs/040-inspecteur-droit-simplifie/`. **`Maquette/decision.png` est hors commit** (modification préexistante, référence visuelle seulement). Rien dans `Scripts/`, `Package.swift`, `Sources/CullingCore/`, `Sources/CullingMedia/`, `Theme.swift`. Aucun push, aucune installation dans `/Applications`.

## 10. Clôture et correspondance (freeze 2026-12-08)

Relecture du diff avant commit : chaque ligne de [correspondance.md](contracts/correspondance.md) garde une destination dans le code ; rien n’a été retiré hors déplacement ou regroupement (pied, en-tête, ordre des sections, `PreviewOptions` absorbé par `InspectorFooter`). Les réserves nommées avant le freeze le restent (C-27, T052, essais réels § 6, objectif −30 % non atteint). **Aucune nouvelle amélioration** après § 8 ter. T052 reste **[ ]** dans [tasks.md](tasks.md).
