# Vérification : 091 autorisation d'écriture

Date : 2026-12-18.

## Phase 1 : caractérisation

`WriteAuthorizationCharacterizationTests` (T001–T006) : vert sur le code d'avant (trois passes), puis vert après la slice. Seule `WriteCharacterizationBox.makeModel` a changé : les trois alertes d'activation injectées sont remplacées par le message préalable (`confirmWriteAuthorization`).

## Phase 2 : nouveaux tests, rouges d'abord

Phase rouge sur une API vide (signatures seules ; les anciennes alertes répondaient « non » sans s'ouvrir) : 21 échecs sur 23 nouveaux tests. Les deux qui passaient déjà : un cas négatif (case cochée sans signet d'écriture) et `Catalog.enableWrites`, écrit avant.

| Fichier | Tests | Couvre |
|---|---|---|
| `LibraryAddWriteChoiceTests` | 6 | US1, FR-001 à FR-004 (T007) |
| `WriteAuthorizationNoticeTests` | 7 | US2, FR-005, FR-006, T008b (T008) |
| `WriteAuthorizationFlowTests` | 10 | US3, US4, FR-008, FR-009, sélecteur (T009–T011) |

Après le code : 29 sur 29 au vert, avec la caractérisation.

## Sabotages

| Sabotage | Résultat |
|---|---|
| Le geste rouvre le parcours (`claimWriteBookmark` dans `notesWritable`) | 3 échecs dans `WriteAuthorizationNoticeTests` (fenêtres comptées 2 et 4 au lieu de 0) |
| Avis pour un type à `false` (`needsNotice`) | 3 échecs, dont `testATypeDisabledByItsMenuShowsNoNotice` |
| « Autoriser… » active tout (`requested` ignoré) | 4 échecs dans `WriteAuthorizationFlowTests` (« seul le type de l'avis », « un type désactivé reste désactivé ») |

Code remis après chaque sabotage ; aucune trace `SABOTAGE` dans les sources.

## T012 : tests existants adaptés

Intention gardée ; seul le moyen d'activer change (avis, menu ou catalogue posé d'avance, au lieu de la modale au clic).

- `NotesWriteActivationTests` : `testLaterThenRestartThenActivateThenDisable` devient `testNoWindowThenRestartThenActivateThenDisable` (aucune fenêtre, choix laissé à `NULL`) ; `testAnOldLibraryAsksForTheFolderOnce` devient `testAnOldLibraryAsksForTheFolderOnlyFromTheNotice` ; `testStarsAndDecisionsLeaveANewLibraryUnchangedUntilEachActivation` attend `NULL` au lieu de `false` et compte zéro fenêtre. `NotesBox` ne prend plus de réponses d'alerte.
- `KeywordWriteActivationTests` : `testDeclineKeepsTheAssociationAndDoesNotAskAgain` devient `testANeverGrantedKeywordStaysLocalWithANoticeAndNoWindow` ; l'activation des mots-clés seuls passe par l'avis (`authorizeFromNotice`) ou par le catalogue posé d'avance (`grantKeywords`) ; l'annulation du dossier part de l'avis.
- `FileWriteModelTests` : le sélecteur n'est plus compté au clic mais après « Autoriser… » ; un signet qui ne s'ouvre pas laisse la note en attente avec l'avis (US2.3), au lieu d'un échec « accès ».
- `KeywordAssociationModelTests`, `CapturePairWriteReportTests` : accord posé d'avance (catalogue ou menu de la bibliothèque).
- `DecisionPresentationTests`, `NoteCompactStatusTests`, `NoteCompactMenuTests` : textes retirés remplacés par ceux de la slice ; l'alerte vérifiée est le message préalable.
- 28 fichiers : `confirmWriteAuthorization` injecté à côté de `chooseWriteFolder`, et retrait des trois injections d'alerte. Sans cela, un test passant par le parcours ouvrirait une vraie alerte : c'est arrivé une fois (passe bloquée, arrêtée à 10 minutes).

## Passe complète

Première passe `./Scripts/test.sh full` : 836 tests, 0 échec XCTest dans les paquets, mais `LocalizationLiteralCeilingTests` en échec : les quatre nouveaux fichiers source n'avaient pas de plafond. Ajout à `Tests/Support/localization-literal-ceiling.json` (0 littéral chacun).

Seconde passe : voir le résultat ci-dessous.

Seconde passe `./Scripts/test.sh full` : **PROFILE full: OK**, `exit=0`. Paquet complet : 836 tests, 65 ignorés, 0 échec ; cas : 2 665 réussis, 89 ignorés, 0 échec ; aucune ligne `error: -[`.

Troisième passe, après la correction de `welcomeDetail` : **PROFILE full: OK**, `exit=0`, 836 tests (65 ignorés), 0 échec ; cas : 2 665 réussis, 0 échec.

## Mesures

| | Avant | Après |
|---|---|---|
| `AppModel.swift` | 5 233 lignes | 5 161 lignes (−72) |
| `LibraryWindow.swift` | 899 lignes | 911 lignes (+12 : entrée du menu contextuel et son branchement) |
| Nouveaux fichiers | | `WriteAuthorization.swift` 114, `WriteAuthorizationPanel.swift` 137, `WriteNoticeView.swift` 39, `LibraryWriteKinds.swift` 53 |

`LibraryWindow.swift` dépasse déjà 800 lignes avant la slice. La clé d'environnement de l'entrée de menu est placée dans `WriteNoticeView.swift` pour limiter l'ajout à la ligne de menu et à son branchement.

## Écarts avec la spec validée

- FR-010 : `chooseWriteFolder` garde sa signature `() -> URL?` et `FolderPicker.grantContext` reste, posé par `WriteAuthorizationFlow`. Raison : 28 fichiers de tests l'injectent.
- Le refus du panneau, quand un autre dossier est validé, réutilise `WriteAuthorization.panelMessage` : aucun texte nouveau.
- `LibraryText.welcomeDetail` disait « une activation séparée pour chacune », faux avec la case de l'ajout. Corrigé à la demande de l'auteur (fr et en) : les étoiles, décisions et mots-clés ne sont écrits qu'après son accord, à l'ajout ou plus tard. Test `testWelcomeSaysReadingComesBeforeConsent` adapté.

## Contrôle sur la machine (T020) : non fait

L'auteur n'a pas pu faire le contrôle sur la machine. La slice est commitée sur la base des tests automatisés seulement. Restent à vérifier à la main :

- le sélecteur d'autorisation s'ouvre sur le dossier parent de la bibliothèque (par exemple `/Volumes/Photos/Photos`), et la bibliothèque y est visible et sélectionnable ;
- les autres dossiers sont grisés, ou refusés à la validation avec le message du panneau, si le bac à sable ignore le délégué du panneau ;
- les textes en anglais (`CULLING_FORCE_LANGUAGE=en`) : case de l'ajout, avis, bouton « Allow writing… », message préalable, entrée du menu.

Non vus non plus à la main : la case dans le panneau d'ajout, l'avis dans l'inspecteur, l'entrée du menu contextuel. Ils sont couverts par les tests du modèle, pas par un rendu réel.

## Bibliothèque déjà connue, ajoutée de nouveau avec la case cochée

La case s'applique : un nouveau signet d'écriture est pris et les trois types passent à « activé », **y compris un type que l'auteur avait désactivé par son menu**. Écart avec la règle du menu contextuel, qui ne rallume jamais un type désactivé. Non corrigé ; noté dans le suivi des chantiers (`specs/README.md`).
