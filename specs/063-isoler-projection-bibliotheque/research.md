# Research: Isoler la portée et la projection de la bibliothèque

## 1. Ce que fait aujourd'hui `recomputeDisplayedPhotos`

Lecture de `MediaHubCullingApp.swift` (état du 2026-12-15, après 062) :

1. portée : `currentScope` → photos candidates (bibliothèque, mot-clé, collection manuelle, personne, période via `PeriodIndex`, note affichée, règle) ;
2. filtres de barre par ET, avec `filterKeywordIDs` ;
3. `resultFileCount` = nombre de fichiers filtrés ;
4. `reloadCapturePairs()` : **lecture catalogue** ;
5. ordre : inversion si `sortDirection == .descending` ;
6. entrées : `BrowsePublication.entries(orderedPhotos:pairs:)` ; photos affichées = photo de chaque identité ;
7. classement contenu : synchronisation du contrôleur, puis réordonnancement ;
8. classement semblable : vérification de génération, relance éventuelle, puis réordonnancement ou grille vide ;
9. publication `browseEntries`, `displayedPhotos` ;
10. sélection : `publishedSelection` (remap ; réduction à la principale si `pendingViewChange`) ;
11. effets : `pendingViewChange = false`, `applySelection`, `syncComparisonAfterGridChange`, panneau de recherche.

28 appelants ; tous passent par cette seule fonction.

Constat pendant l'implémentation : `buildBrowseSnapshotForContentSearch` recopiait les étapes 1-2 et 5-6 à l'identique, sans relire les couples. Elle utilise désormais `LibraryProjection.base` avec les couples déjà en mémoire : même sortie, une copie de moins.

## 2. Décision : un type pur à trois fonctions

- **Choix** : `enum LibraryProjection` avec `base(_:)`, `ranked(_:order:pathSort:photos:)` et `selection(...)`.
- **Pourquoi** : les étapes 1-3, 5-6 et 10 sont déterministes à partir de valeurs. Les étapes 4, 7-8 (parties « effets ») et 11 ont des effets et restent dans `AppModel`.
- **Rejeté** : un objet à état (`ProjectionSession`) — rien à mémoriser ; un protocole de classement — deux implémentations seulement, abstraction spéculative (principe VIII).

## 3. Décision : la note affichée et les décisions comme valeurs de lecture

`FilterCriteria.matches` demande la décision et une fermeture de note. La note affichée dépend d'état d'`AppModel` (note locale, note lue, écriture). La projection reçoit `decisions` (dictionnaire) et `displayedNote: (Int64) -> DisplayedNote`. La fermeture est paresseuse comme aujourd'hui : la note n'est calculée que si un critère d'étoiles ou la portée « note » la demande.

- **Rejeté** : précalculer toutes les notes — changerait le coût du recalcul.

## 4. Décision : la portée reste dérivée

`currentScope` reconstruit un `ViewScope` depuis les propriétés publiées que les vues observent. Les remplacer par une seule valeur stockée changerait les publications SwiftUI. La projection reçoit le `ViewScope` déjà calculé : c'est la représentation explicite demandée par l'audit, sans toucher aux vues.

## 5. Décision : un réordonnancement commun aux deux classements

Contenu et semblables dupliquent : index des entrées par identité, `compactMap` des identités classées, tri de session par chemin (`LibraryPathOrder`), puis photos par identité. `ranked` porte cette partie. Chaque classement garde :

- contenu : `syncContentSearchRanking`, garde d'état, fenêtre visible, et « aucune entrée classée → grille non classée » ;
- semblables : garde de génération et de candidats, `refreshRanking()`, cas « aucun candidat comparable → grille vide ».

Différence préservée : le contenu ne remplace la grille que si au moins une entrée classée existe ; le semblable remplace même par une liste vide. `ranked` rend la liste ; le choix d'appliquer reste à l'appelant.

## 6. Décision : la lecture des couples reste dans `AppModel`

`reloadCapturePairs()` lit le catalogue sur le fil principal à chaque recalcul. C'est préexistant, hors périmètre (« pas de requête catalogue nouvelle »). La projection reçoit les couples déjà lus.

## 7. Sélection : règle conservée telle quelle

Le remappage utilise les entrées **non classées** (avant et après) et, pour la réduction, les identités **affichées** (classées). C'est le comportement actuel ; il est conservé et caractérisé, pas corrigé.

## 8. Couverture existante et manque

Couvert : transitions de portée (`ScopeTransition*`), tout sélectionner, filtres de barre, recherche par contenu (classement après filtre, retrait de pastille, tri de proximité), recherche semblable, étoile-conserver, couples.

Manque (audit F1) : « filtre appliqué + recherche par contenu + sélection ». Ajouté dans `ContentSearchModelTests` : résultat classé, sélection de deux photos, filtre qui en retire une → la retirée quitte la grille et la sélection, l'autre reste sélectionnée, la grille reste classée, la requête n'est pas réencodée ; retrait du filtre → la photo revient dans le classement, sans revenir dans la sélection.
