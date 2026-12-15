# Research — slice 070

## 1. Couple : où corriger

`GroupActionPanel` passe `coupleIdentity` à `DecisionPanelState.group`, qui l'utilise déjà pour la décision (bouton de la prise actif, « Décisions variées » pour l'écart). La note ignore `coupleIdentity` et résume les deux membres. **Décision** : dans `DecisionPanelState.group`, quand `coupleIdentity` est fourni, la note vient de `ratingKeys[identité]` ; la légende ajoute la phrase de différence si la clé du DNG diffère. Le clic d'étoile de l'inspecteur compare déjà à `state.rating` : il suit donc la note du JPEG, comme `sharedStarNote()` de la grille.

## 2. Publication atomique

Les cinq `observe…` publient sur la file principale, chacun à son rythme. `FileWriteCoordination.conclure` enregistre état d'écriture et jeton de fichier dans une même transaction, mais deux observations différentes les publient. **Décision** : `Catalog.observeNoteSources(inLibrary:)` suit les cinq lectures dans une seule `ValueObservation` (un seul instantané, une seule transaction de lecture). `AppModel` remplace ses cinq abonnements par un seul, affecte les cinq dictionnaires puis appelle une fois `noteSourcesChanged`, `settleAgreedNotes` et `publishMemberWriteReport`. Les cinq fonctions `observe…` publiques restent (tests et autres appelants).

**Alternatives** : regrouper côté application avec un délai — rejeté (non déterministe).

## 3. Ordre de la ligne d'état

`NoteCompactPresentation.resolveStatus` : à vérifier → conflit → différence → écriture en cours → échec → attente → écrite. **Décision** : écriture active (`writingNow`, `queuedWrite`) remonte juste après « à vérifier ». Un enregistrement `pending` seul n'en est pas une : il veut dire « note retenue, pas écrite » (`rememberUnwritten`), et le test d'inspecteur existant (`testMenuMarkAndConflictStayVisibleAndRenderingWritesNothing`) montre qu'un conflit doit rester visible dans ce cas. Il garde sa place d'origine. Les actions de résolution sont masquées pendant ce temps ; « Annuler l'écriture » reste.

## 4. Taille

`CatalogRatings.swift` fait déjà 588 lignes : l'observation groupée va dans un fichier neuf `CatalogNoteSources.swift`. `MediaHubCullingApp.swift` (5 627) ne grossit pas : cinq abonnements deviennent un.
