# Chantier : AppModel et gros fichiers → types propres

Date : 18 décembre 2026. Branche `refactor/appmodel-types`, étiquette de départ
`chantier-depart` (= `main` à `a7b0d3c`). Journal de reprise :
[`07-journal.md`](07-journal.md).

Ce document est le plan. Il n'ouvre aucune fonctionnalité et ne change aucun
comportement, texte, clé de traduction, donnée ou schéma. Les audits précédents
(`06-audit-complexite-et-slices.md`) restent la référence sur la dette ; ce plan
en reprend la suite pour `AppModel` et les fichiers de plus de 500 lignes.

## 1. État de départ (mesuré le 2026-12-18)

- `Sources/` : 298 fichiers Swift, 59 950 lignes. **17 fichiers au-dessus de
  500 lignes** :

  | Fichier | Lignes |
  |---|---:|
  | `MediaHubCulling/AppModel.swift` | 5 009 |
  | `MediaHubCulling/FilterBar.swift` | 1 237 |
  | `MediaHubCulling/LibraryWindow.swift` | 904 |
  | `MediaHubCulling/DecisionCommandBar.swift` | 899 |
  | `CullingCore/CatalogRelocation.swift` | 800 |
  | `CullingCore/CatalogRelocationProposals.swift` | 788 |
  | `MediaHubCulling/PhotoGridView.swift` | 763 |
  | `CullingCore/Catalog.swift` | 698 |
  | `CullingMedia/HEICNoteWriter.swift` | 695 |
  | `CullingMedia/ThumbnailDiskIndex.swift` | 637 |
  | `MediaHubCulling/RelocationProposalViews.swift` | 607 |
  | `CullingCore/CatalogRatings.swift` | 597 |
  | `MediaHubCulling/ContentSearchText.swift` | 575 |
  | `MediaHubCulling/AppModel+ContentSearchModel.swift` | 550 |
  | `MediaHubCulling/ViewerController.swift` | 521 |
  | `MediaHubCulling/RelocationSheet.swift` | 521 |
  | `MediaHubCulling/ViewerCanvas.swift` | 517 |

  (Fichiers de 400 lignes et plus : journal, entrée « Étape 0 ». Liste complète
  reproductible depuis l'étiquette `chantier-depart`.)
- `AppModel` (classe + toutes ses extensions) : **536 membres non privés**
  (450 ouverts en lecture et écriture, 86 `private(set)`), 217 privés.
  Comptage : déclarations de premier niveau du corps de la classe et des
  `extension AppModel`, `private`/`fileprivate` exclus ; `private(set)` compté
  comme ouvert (lisible dans le module).
- Avertissements du compilateur (compilation propre, debug, tests compris) :
  **73** uniques (1 dans `Sources/`, 72 dans `Tests/`).
- Passe complète : **2 695 réussis, 90 sautés, 0 échec**.
- Bancs fenêtre affichée (release) : voir journal, entrée « Étape 0 ».

## 2. Méthode commune

**Pas de découpage préalable en extensions.** Chaque sujet sort directement
d'`AppModel` vers un vrai type : on évite d'élargir des membres `private` à tout
le module pour les besoins d'un fichier d'extension. Le test de garde des vues
prévu pour cette variante n'est donc pas nécessaire ; l'état des sous-modèles est
`private(set)` ou privé, ce qui interdit déjà `model.x.y =` et `$model.x.y` dans
les vues.

**Forme d'un sous-modèle** (patron `FilterPanelModel` 065,
`SemanticSearchSession` 067, `ContentSearchRanking` 094, `RelocationModel` 061) :

- `@MainActor final class`, possédé par `AppModel` en `let` ;
- **observé** (`ObservableObject`, `@Published private(set)`) seulement si une
  vue affiche son état. `AppModel` relaie alors son `objectWillChange`, comme
  pour `filterPanelModel` et `semanticSession` : les vues qui observent
  `AppModel` sont invalidées exactement aux mêmes moments qu'avant (aucun
  changement de rendu, aucun coût de rendu en plus) ;
- **non observé** (coordinateur simple) sinon ;
- il ne lit ni n'écrit `AppModel` directement : il reçoit ses dépendances
  (catalogue, bibliothèque affichée, focus de la grille, recalcul de la grille)
  par fermetures ou par un petit protocole hôte, comme `RelocationModel` ;
- les effets transverses (portée, sélection, viewer, focus) restent dans
  `AppModel`, qui appelle le sous-modèle.

**Pas de façade de confort.** Les vues et les tests lisent `model.sujet.x`. Une
façade d'une ligne n'est gardée que si elle porte une règle qui combine
plusieurs sujets ; elle est alors notée au journal. Le compteur de membres
ouverts d'`AppModel` doit baisser à chaque slice qui touche `AppModel`.

**Découpage des autres gros fichiers.** Déplacement pur, un type (ou une famille
de types très liés) par fichier, nommé d'après le type. Un `private` qui doit
traverser un fichier devient `internal` (jamais `public`) et la liste est notée
au journal.

**Taille d'une slice.** Au plus environ 600 lignes de diff hors tests, **lignes
déplacées à l'identique non comptées** (vérifiées avec `git diff
--color-moved=zebra --color-moved-ws=allow-indentation-change`). Au-delà, la
slice est coupée en deux.

**Fichiers neufs et cliquet de localisation.** Chaque fichier neuf reçoit une
entrée `0` dans `Tests/Support/localization-literal-ceiling.json` (plafond nul,
ce n'est pas une exemption). Si un code exempté (diagnostic interne) change de
fichier, l'exemption suit le code : c'est noté au journal avec la raison.

**Sabotages.** Au moins deux par slice, faits dans le code déplacé, repérés par
un test, puis annulés ; `git diff` vide sur le fichier avant de poursuivre.

**Bancs.** `StarClickMeasureTests` (`MEDIAHUB_MEASURE_STAR_WINDOW=1`) et
`ContentSearchRankingMeasureTests`, release, fenêtre affichée, pour toute slice
qui touche le clic, la grille, la recherche ou l'inspecteur. Régression tolérée :
10 % sur les médianes. Toute slice d'`AppModel` dont le sous-modèle est observé
est considérée comme touchant l'inspecteur (relais d'invalidation) : bancs
systématiques.

## 3. Slices, du moins risqué au plus risqué

Légende du risque : **faible** (sujet isolé, quelques vues), **moyen** (sujet
relié à la portée, à la grille ou à la sélection), **élevé** (carrefour de
publication). **ARRÊT** : arrêt obligatoire avant la slice (circuit d'écriture
dans les fichiers photo), plan de la slice présenté, accord attendu.

### Bloc A — petits sujets isolés d'`AppModel` (point d'arrêt à mi-parcours après A4)

**A1 — Liste des mots-clés.** Sort : `isKeywordListOpen`, `libraryKeywords`,
`keywordSearchText`, l'observation de la liste, `visibleLibraryKeywords`,
`toggle/open/load/close/releaseKeywordList`, `setKeywordSearchText`.
Type : `KeywordListModel` (observé : liste au-dessus de la grille, barre de
filtre). Reste dans `AppModel` : les gardes de focus qui lisent « liste
ouverte », la fermeture de la liste au changement de portée.
Caractérisation : ouverture/fermeture et focus de la grille, recherche dans la
liste (réduit la liste, jamais la grille), mise à jour par observation, liste
vidée au changement de bibliothèque, `requestGridFocus` sans effet liste
ouverte. Risque : faible.

**A2 — Liste des personnes.** Sort : `people`, `peopleReadLimits`,
`isPeopleListExpanded`, leurs observations, `peopleRows`, `visiblePeopleRows`,
`collapsedPeopleRowCount`, `togglePeopleList`. Type : `PeopleListModel`
(observé : section « Personnes »). Reste : `activePerson` et la vue d'une
personne (portée), avec la mise à jour de l'orthographe affichée.
Caractérisation : ligne d'une personne active disparue, repli à 8 lignes,
orthographe suivie, remise à zéro au changement de bibliothèque. Risque : faible.

**A3 — Arbre des périodes.** Sort : `periodIndex`, `expandedYears`,
`isPeriodTreeCollapsed`, `rebuildPeriodIndex`, `hasPeriodTree`,
`isYearExpanded`, `toggleYear`, `togglePeriodTree`. Type : `PeriodTreeModel`
(observé : arbre de la barre latérale ; l'index est aussi lu par la
projection). Reste : `activePeriod` (portée) et `selectPeriod`, qui demande au
sous-modèle de déplier l'année. Caractérisation : années dépliées réduites aux
années présentes après relecture, dépliage à la sélection d'une période, remise
à zéro au changement de bibliothèque, relance de la même bibliothèque.
Risque : faible.

**A4 — Focus de l'inspecteur.** Sort : `keepsInspectorFocus`,
`activationIsPointer`, `performFromInspector`, `performInspectorSetting`,
`returnFocusAfterAction`. Type : `InspectorFocusPolicy` (non observé). Reste :
`requestGridFocus`. Caractérisation : clic souris → la grille reprend ;
activation clavier → la commande garde le focus ; avance automatique → la
grille reprend. Risque : faible (mais touche l'inspecteur : bancs).

→ **Point d'arrêt à mi-parcours** après A4.

### Bloc B — découpage des gros fichiers de vues et de textes (déplacement pur)

**B1 — `FilterBar.swift` (1 237)** : textes et présentations, layout générique,
en-tête et menus, pastilles et états de recherche, panneau de filtres, chacun
dans son fichier. Caractérisation : tests `FilterBar*`, `FilterPanel*`,
`ContentSearchHeaderLayoutTests` existants ; ajout seulement si un type déplacé
n'a pas de test. Risque : faible. Bancs (en-tête de recherche).

**B2 — `LibraryWindow.swift` (904).** Risque : faible. Bancs (fenêtre).

**B3 — `DecisionCommandBar.swift` (899)** : contrat (identifiants, métriques,
styles) séparé du rendu et des sous-vues. Aucune règle de note ou d'écriture ne
bouge (elles sont déjà dans des builders purs depuis 066). Risque : faible.
Bancs (inspecteur).

**B4 — `RelocationProposalViews.swift` (607) et `RelocationSheet.swift`
(521).** Risque : faible.

**B5 — `ContentSearchText.swift` (575)** : textes regroupés par surface. Aucune
clé ni valeur ne change ; les tests de localisation vérifient les clés.
Risque : faible.

**B6 — `ViewerCanvas.swift` (517) et `ViewerController.swift` (521).**
Caractérisation : `ViewerControllerTests`, `ViewerModelTests`,
`ViewerLayoutTests`, `ViewerCharacterizationTests`. Risque : faible à moyen
(zoom, AppKit).

**B7 — `PhotoGridView.swift` (763)**, au-dessus de 500 lignes par décision de
064 (SC-003) : séparer source de données / mise à jour et restauration de
sélection en extensions de fichier distinct si le découpage reste un
déplacement pur ; sinon exception maintenue et justifiée au journal.
Risque : moyen (grille). Bancs.

**B8 — `ThumbnailDiskIndex.swift` (637)** (cache de vignettes hors des dossiers
de photos). Risque : faible.

**B9 — `CatalogRelocation.swift` (800) et `CatalogRelocationProposals.swift`
(788)** : extensions de `Catalog` découpées par opération. SQL identique au
caractère près, aucune migration. Risque : moyen (catalogue).

**B10 — `Catalog.swift` (698)** : ouverture, migrations et observation en
fichiers distincts ; migrations déplacées à l'identique, aucun changement de
schéma. Risque : moyen.

### Bloc C — sujets d'`AppModel` reliés à la portée ou à la grille

**C1 — Informations de la photo sélectionnée.** Sort : `keywordInfo`,
`peopleInfo`, leurs observations, `selectedKeywordInfo`, `selectedPeopleInfo`,
`selectionChangedForKeywords`. Type : `SelectedPhotoInfoModel` (observé :
inspecteur). Caractérisation : jamais l'information d'une sélection
précédente, réponse lente pour une ancienne photo ignorée. Risque : moyen.
Bancs.

**C2 — Présentation de la bibliothèque.** Sort : `sortDirection`,
`displayMode`, `showThumbnailFileNames`, `keepInspectorVisible`,
`presentationRevealToken`, `openPresentationMenu`, `advanceAfterDecision`,
`automaticTechnicalReading` et leurs préférences. Type :
`LibraryPresentationModel` (observé). Caractérisation : lecture et écriture des
préférences, jeton de révélation seulement sur un vrai changement, recalcul de
la grille au changement de sens. Risque : moyen. Bancs.

**C3 — Collections intelligentes.** Sort : `collections`, `collectionDraft`,
`pendingCollectionDeletion`, observations, création/renommage/suppression,
enregistrement depuis l'en-tête ou le panneau. Type : `SmartCollectionsModel`
(observé). Reste : application d'une règle (portée). Risque : moyen.

**C4 — Collections manuelles.** Sort : `manualCollections`,
`membershipCollectionIDs`, `pendingMissingForgetID`, observations, ajout et
retrait de membres. Type : `ManualCollectionsModel` (observé). Reste :
`memberPhotoIDs` (portée). Risque : moyen.

**C5 — Retrait d'une bibliothèque.** Sort : `pendingLibraryWithdrawal`,
demande, annulation, confirmation, choix de la bibliothèque suivante. Type :
`LibraryWithdrawalModel` (observé). Risque : moyen (bibliothèque active).

**C6 — Glisser vers une collection.** Sort : `photoDragCount`,
`photoDropCue`, `draggedPhotos`, les gestes de glissement. Type :
`PhotoDragModel` (observé). Écrit seulement des appartenances dans le catalogue,
jamais un fichier. Risque : moyen.

**C7 — Vue agrandie et comparaison.** Sort : `isViewerOpen`, `isComparing`,
`compareMark`, ouverture, fermeture, synchronisation. Type :
`ViewerSessionModel` (observé). Reste : la règle « la sélection pilote la vue
agrandie » (appel depuis la sélection). Risque : moyen. Bancs.

**C8 — Lecture technique.** Sort : `technicalReadings`, `technicalJob`,
`technicalNotice`, tâche, porte, automatisme (en partie déjà dans
`TechnicalReadingSession.swift`, extension d'`AppModel`). Type :
`TechnicalReadingModel` (observé). Risque : moyen.

**C9 — Gestion du modèle sémantique.** Sort : disponibilité, source, import,
restauration, retrait de copie (`AppModel+ContentSearchModel.swift`, 550).
Type : `SemanticModelManager` (observé : réglages, bandeau). Risque : moyen.

**C10 — Recherche par contenu.** Sort : l'état `contentSearch*` restant,
contrôleur, panneau bloquant, jeton figé. Type : `ContentSearchModel`
(observé). Risque : élevé (grille, classement). Bancs.

**C11 — Recherche de photos semblables.** Type : `SimilarPhotoSearchModel`.
Risque : moyen. Bancs.

**C12 — Barre de filtres combinables.** Sort : `filters`, `filterSearchText`,
`filterSearchMode`, `contentSearchDraftText`, `isFilterSearchFocused`,
critères de date et de lieu (statistiques, sources). Type : `FilterBarModel`
(observé), qui reprend la relation avec `FilterPanelModel`. Risque : élevé.
Bancs.

**C13 — Couples : consultation et séparation.** Sort : `consultedByEntry`,
`capturePairs`, consultation JPEG/DNG, séparer/regrouper, `pairContext`. Type :
`CapturePairBrowsing`. Le bilan d'écriture d'un couple (`memberWriteReport`)
n'en fait **pas** partie (circuit d'écriture, bloc W). Risque : élevé.

**C14 — Portée de la vue.** Sort : `keywordFilter`, `activeCollectionID`,
`memberPhotoIDs`, `activePerson`, `activePeriod`, `activeNoteFilter`,
`ruleCriteria`, identifiants et observations de portée, `replaceScope`. Type :
`ViewScopeModel` (observé). Reste dans `AppModel` : l'application de la
projection et la sélection. Risque : élevé. Bancs.

### Bloc W — circuit d'écriture dans les fichiers photo (chacune : **ARRÊT**)

**W1 — Sélecteur de mots-clés et écritures de mots-clés.** Sort :
`keywordPicker*`, `keywordNotice`, cibles, ajout et création, présences.
Type : `KeywordPickerModel`.

**W2 — Autorisation d'écriture.** Sort : `writeNotice`, `authorize*`,
`claimWriteBookmark`, `writeGrantInvalid`, choix stockés par type d'écriture.
Type : `WriteAuthorizationModel`.

**W3 — État des notes.** Sort : `ratings`, `ratingClears`, `fileRatings`,
`ratingSync`, `fileWrites`, index de note, épingles d'affichage, présentation
de la note sélectionnée. Type : `NoteStateModel`.

**W4 — Planification des écritures de note.** Sort : écriture directe, reprise,
abandon, registre de groupe, bilan d'un couple. Type : `NoteWriteScheduling`
(au-dessus de `NoteWriteCoordinator`, inchangé).

**W5 — Décisions et étiquettes de choix.** Sort : `decisions`, `pickSync`,
`pickNotice`, `pickAttention`, révision, erreur de décision. Type :
`DecisionModel`.

**W6 — Actions groupées et annulation.** Type : `GroupActionModel`.

**W7 — `HEICNoteWriter.swift` (695)**, déplacement pur dans `CullingMedia`.

**W8 — `CatalogRatings.swift` (597)**, déplacement pur dans `CullingCore`.

## 4. Après le chantier

`AppModel` doit ne garder que : bibliothèques et bibliothèque active,
sélection (et la cible des gestes), découverte et actualisation, application de
la projection, câblage des sous-modèles et fermeture. Ce qui resterait au-dessus
de 500 lignes est justifié au journal, fichier par fichier.

## 5. Ajustement après le bloc A (2026-12-18)

Le bloc A a retiré 115 lignes d'`AppModel` (petits sujets). Estimation des
blocs restants (lignes retirées d'`AppModel.swift`, câblage déduit) : bloc B
0 (mais 11 à 12 fichiers ramenés sous 500) ; bloc C ≈ 3 000 ; bloc W ≈ 1 500.
Sans ajustement, `AppModel` finirait vers 800-900 lignes : la découverte, les
relances et l'`init` resteraient trop gros. Ajustements, sans changer l'ordre
des blocs à risque :

- **B regroupé** en 6 slices par famille à risque égal : B1 `FilterBar` ;
  B2 `LibraryWindow` ; B3 `DecisionCommandBar` ; B4 vues de rapprochement +
  `ContentSearchText` ; B5 `ViewerCanvas` + `ViewerController` + `PhotoGridView`
  (AppKit) ; B6 `ThumbnailDiskIndex` + `CatalogRelocation*` + `Catalog`
  (cœur). Chaque slice reste sous ~600 lignes changées hors déplacements purs.
- **C15 ajoutée** (après C14, avant W) : mécanique de découverte et de relance
  (`refreshAccessAndDiscover`, progressions, fin de lecture des mots-clés)
  vers `LibraryRunCoordinator` ; `AppModel` garde les points d'entrée
  (ouvrir, actualiser, arrêter). Risque : moyen.
- Les constructions des coordinateurs d'écriture quittent l'`init` avec leur
  slice W.

Cible révisée en fin de chantier : `AppModel.swift` ≈ 450-500 lignes,
≈ 130 membres non privés (± 30).

## 6. Exception écrite : `AppModel.swift`, coordinateur central (2026-12-19)

**Exception à la règle des 500 lignes** (Principe VIII), acceptée par
l'auteur avant la fusion. `AppModel.swift` reste au-dessus de 500 lignes
(3 999 à la fin du chantier) parce qu'il est le **coordinateur central**.
Il garde l'état que la coordination relie : bibliothèque affichée, photos,
grille affichée, entrées, sélection, sessions, confirmations. Il garde aussi
les transitions qui lisent et écrivent ensemble plusieurs des 24 sous-modèles.
La justification détaillée, thème par thème, est au journal (« Justification
de l'exception `AppModel` »).

**Conditions de l'exception :**
- **Cliquet** : `AppModelLineCeilingTests` (profil fast) échoue au-dessus de
  4 000 lignes, avec le message « mets le nouveau code dans un sous-modèle ».
  Le plafond ne fait que baisser : on le descend après chaque extraction et on
  ne le monte jamais.
- **Nouveau sujet** : il va dans un sous-modèle (`@MainActor final class`, état
  `private(set)` ou privé, observé seulement si une vue l'affiche). `AppModel`
  n'y ajoute que le branchement.
- **Découpage en fichiers d'extension** : non retenu. Il ouvrirait de 7 à 18
  membres privés par section (mesures au journal, bloc D).
- **Second chantier**, environ 435 lignes à risque faible ou moyen : noté dans
  `docs/06-audit-complexite-et-slices.md`. Les deux candidats qui touchent
  l'écriture dans les fichiers restent derrière un arrêt obligatoire.
