# Plan — slice 054, traduction anglaise

**Date** : 2026-12-13  
**Spec** : [spec.md](spec.md)  
**Glossaire** : [glossary.md](glossary.md)

## Principes

| Principe | Application |
|---|---|
| I | La personne peut trier en anglais. Aucune fonction nouvelle. |
| II | Swift natif, catalogue `Localizable.xcstrings` déjà en place. |
| III | Aucune écriture dans les photos. |
| IV | Aucun texte localisé n'est stocké (audit 053). |
| V | Pas de travail lourd nouveau. |
| VI | Tests sur le catalogue et des aperçus forcés. Les assertions françaises restent. `verify-french-test-coverage.sh` contre le commit 053. |
| VII | Anglais livré par le catalogue et `L10n`. `CullingCore` ne produit pas de phrase. Formats via `AppLocale`. Pas de logique sur les libellés. Pluriels du catalogue. Scripts shell hors périmètre. |

Constitution : aucun amendement. Le principe VII décrit déjà cette livraison.

## Lots

Environ 1 299 clés, 1 338 unités de texte. Onze lots, dans l'ordre des préfixes. Le français n'est jamais réécrit. La fusion se fait par un script hors dépôt qui ne remplace que les valeurs `en`.

| Lot | Préfixes | Clés |
|---|---|---|
| 1 | AppModel, AppShellText, DebugBootstrap, WelcomeView, LibraryContent, LibraryText, LibraryWindow, LibraryActivityText, SidebarRow, RefreshMenuItem, DiscoveryFailure, SemanticModelNotice, SemanticModelRemovalAlert, SemanticModelFolderPicker | 97 |
| 2 | DecisionAction, DecisionChoice, DecisionChoiceCopy, DecisionPanel, DecisionRatingCopy, DecisionMarkStyle, CompactDecisionState, GroupActionText, GroupActionPanel, GroupRatingSummary, GroupResultBanner, RatingText, RatingLabel, RatingSync, NoteCompactPresentation, NoteBand, NoteDifferenceContent, NoteFilterText, NoteFilterBar, NoteFilterSection, StarFilterMenu, ShortcutHint, HeaderMenuButton, FiltersButton | 187 |
| 3 | FilterBarText, FilterCriteria, FilterSearchField, FilterSearchRow, FilterChips, FilterOptionRow, FilterPanelSection, FilterPanelView | 72 |
| 4 | InspectorHeader, InspectorLine, InspectorFooter, InspectorHeaderModel, InspectorFocusRing, InspectorTextHit | 26 |
| 5 | KeywordFilterText, KeywordPanel, KeywordRefreshText, KeywordWriteFailure, KeywordAssociationPicker, KeywordFilterBar, KeywordRefreshStatusLine, KeywordListView, KeywordSummaryLine | 96 |
| 6 | CollectionText, ManualCollectionText, CollectionNameSheet, CollectionMembershipPanel, CollectionRule, CollectionRowView, ManualCollectionBar, ManualCollectionRowView | 74 |
| 7 | PeopleText, PeopleSection, PersonPanel, PersonBar, PeriodText, PeriodBar | 83 |
| 8 | RelocationText, RelocationSheet, RelocationAttachPanel, RelocationBanner, RelocationProposalGroupView, RelocationSidebarRow, RelocationSearchPanel | 196 |
| 9 | ContentSearchText, ContentWeakMatch, ContentSearchDetailsPopover | 196 |
| 10 | TechnicalCopy, TechnicalChip, TechnicalExperimentLaunch, TechnicalFailure, TechnicalReading, HEICNoteRefusal, FileWriteCopy, PickSyncText, PickNotice, CapturePairText, CoupleWriteReport | 209 |
| 11 | ViewerText, CompareText, PhotoDragText, PhotoGrid, Format | 63 |

Après chaque lot : plus aucun `[TEST en]` sur les clés du lot, puis `./Scripts/test.sh fast`.

## Livraison

1. `AppLanguage.shippedLanguages = [.fr, .en]`.
2. `CFBundleLocalizations` = fr, en dans `run-app.sh` et `install-app.sh`. `CFBundleDevelopmentRegion` reste `fr`.
3. `embed-localization-bundle.sh` copie `Resources/AppInfoPlistStrings/{fr,en}.lproj` dans le `.app`. Test sur le `.app` assemblé. Aucun `NS*UsageDescription` aujourd'hui : le test le constate et vérifie que les deux fichiers de nom sont présents et cohérents.
4. Allowlist d'identité : une valeur `en` égale à `fr` n'est acceptée que si la clé ou la valeur exacte est justifiée (OK, jeton `%#@count@`, formats `·` et `—`, sigles).
5. Test : zéro `[TEST en]` dans toutes les unités, pas seulement l'échantillon.
6. Test : pour chaque clé, `en` existe, est non vide, a les mêmes spécificateurs (même multiset : l'ordre d'apparition peut changer si les indices positionnels restent les mêmes) et les mêmes variations de pluriel.
7. Aperçu : `Format.photoCount` 0/1/2/5/1000, `DecisionAction`, mois 1…12, `Format.bytes`, tri des personnes en anglais, dates de fichier. Les assertions françaises ne changent pas de langue.
8. `ForbiddenJudgementWords` : table `en`, garde active parce que `en` est livré. Les tests de domaine relisent les phrases dans la langue courante.

## Hors périmètre

Pas de réglage de langue. Pas d'autre langue. Pas de messages de scripts. Pas de commit ni de push avant le retour de Cyril.

## Vérification

`./Scripts/test.sh fast` après les lots, puis `./Scripts/test.sh full`, puis `./Scripts/verify-french-test-coverage.sh` sur le commit 053 (`911e4ed`). Détail dans [verification.md](verification.md).
