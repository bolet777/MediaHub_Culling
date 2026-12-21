# Chantier fluidité de la galerie — analyse et plan en slices

Date : 2026-12-20. Base analysée : `3aa0e20` (`main`, arbre propre).

Ce document est une analyse et un plan. Il ne change aucun comportement. Les
règles durables restent celles de la constitution
(`.specify/memory/constitution.md`), en particulier les principes V
(interface réactive, travail lourd hors du fil principal), VI (essais sur
données temporaires, comptes rendus distincts) et VIII (concurrence,
publications, caches bornés, aucune optimisation sans mesure avant/après). Il
ne les recopie pas.

Sources réutilisées, sans les dupliquer :

- `docs/06-audit-complexite-et-slices.md`, §3 F2, §7 (points à mesurer, essai
  `@Observable`) ;
- slices [012](../specs/012-large-library-performance/spec.md) (grandes
  bibliothèques), [031](../specs/031-bound-thumbnail-cache/spec.md) (cache
  borné), [055](../specs/055-grille-ancrage-defilement-largeur/spec.md)
  (ancrage), [057](../specs/057-fluidite-defilement-contenu/research.md)
  (défilement « Contenu »), [064](../specs/064-contrat-grille-photos/spec.md)
  (contrat de grille), [084](../specs/084-ouverture-rapide/verification.md)
  (ouverture), [089](../specs/089-clic-etoile-instantane/spec.md) et
  [090](../specs/090-clic-etoile-fluide/verification.md) (clic étoile, fenêtre
  affichée).

Niveaux de preuve utilisés dans tout le document :

- **Code** : le mécanisme se lit dans le code cité ; son coût n'est pas mesuré
  dans l'application.
- **Micro** : micro-mesure synthétique faite pour cette analyse, sur une copie
  isolée du mécanisme, hors application (§5).
- **Réel** : mesure dans l'application ou sur données réelles, faite par une
  slice antérieure ou par cette analyse en lecture seule.
- **Hypothèse** : plausible d'après le code, à vérifier par le protocole (§6).

---

## 1. Synthèse

**Le moteur de grille donne un résultat synthétique encourageant.**
`NSCollectionView` virtualise réellement : cellules réutilisées, vignettes
demandées à l'affichage et annulées hors écran, diff incrémental, pastilles
mises à jour sans recharger l'image, décodage ImageIO hors du fil principal
et forcé au décodage (`kCGImageSourceShouldCacheImmediately`), image posée
sur un calque. Mesuré hors application, avec des cellules vides et une
fenêtre hors écran, un pas de défilement de la disposition coûte 0,1 ms à
10 000 éléments et 0,7 ms à 500 000 (§5, B). Ce chiffre ne couvre ni les
cellules réelles, ni SwiftUI, ni la composition à l'écran : il ne permet pas
de conclure sur toute la chaîne d'affichage. Il indique seulement qu'aucun
indice ne justifie aujourd'hui une réécriture ni un changement de framework.

**Les freins probables sont autour de la grille.** Ils tiennent en cinq
familles :

1. **La fenêtre SwiftUI se remesure pendant le défilement.** La 057 a établi
   qu'à chaque nouvelle rangée, le cycle d'affichage rappelait
   `NSHostingView.layout()` → `minSize()` → la mesure SwiftUI de toute la
   fenêtre. Elle a retiré la vue la plus chère à mesurer. Elle n'a pas retiré
   le mécanisme : toute vue coûteuse à mesurer, présente surtout en mode
   « Contenu », le réactive. Plusieurs vues de ce type ont été ajoutées ou
   modifiées depuis (§4).
2. **Chaque publication d'`AppModel` réévalue toute la fenêtre.** Une trentaine
   de sous-modèles relaient leur `objectWillChange` vers `AppModel`
   (`AppModel.swift:409-474`). La grille est réappliquée à chaque fois, même
   pour un détail sans rapport. L'analyse sémantique publie deux fois par
   photo traitée.
3. **Le cache de vignettes plafonnerait le débit à froid.** Chaque vignette
   produite réécrit deux fois tout l'index JSON du cache, sur une file série
   que chaque chargement attend ; le plafond est estimé, pas encore observé
   dans l'application. Le cache disque (1 Gio) ne tient qu'environ
   18 500 vignettes : à 81 102 photos, le chemin « froid » est l'état normal.
4. **Des coûts proportionnels à N subsistent sur le fil principal.** Recherche
   linéaire par identifiant pour chaque pastille ou bande changée, et à chaque
   pas de défilement ; disposition qui interroge la taille de chaque élément à
   l'ouverture et à chaque transition de largeur ; projection complète de la
   bibliothèque, avec une lecture SQLite, à chaque recalcul.
5. **La file de décodage ne sait pas ce qui est visible.** Elle est FIFO, ne
   retire pas les demandes annulées, et l'aperçu de l'inspecteur attend
   derrière les vignettes en file. Rien n'est préchargé.

Le symptôme « défilement saccadé après une recherche Contenu » a déjà été
corrigé une fois (057, 2026-12-14). Le fait qu'il soit de nouveau rapporté
s'accorde avec la famille 1, mais **la cause actuelle n'est pas établie** :
aucune mesure n'a été faite depuis la 057, et le banc de la 057 n'a pas été
conservé. La première slice recommandée est donc un banc reproductible et le
diagnostic mesuré de ce symptôme (§8, G1).

---

## 2. Architecture actuelle : des données à l'écran

### 2.1 Bibliothèque → liste des résultats

1. **Catalogue** : `Catalog.observePhotos` (`CullingCore/Catalog.swift:386`)
   relit toutes les photos de la bibliothèque sur le fil de lecture GRDB à
   chaque transaction qui touche la table, retire les doublons, puis livre le
   tableau complet sur le fil principal. Une relecture coûte 0,29 s à 81 102
   photos (**Réel**, 084).
2. **Projection** : `AppModel.recomputeDisplayedPhotos`
   (`AppModel.swift:1026`, environ 30 appelants) s'exécute sur le fil
   principal. Elle relit les couples JPEG + DNG dans SQLite
   (`CapturePairBrowsing.reload`, lecture synchrone), puis
   `LibraryProjection.base` filtre, inverse l'ordre, construit les entrées et
   un dictionnaire identifiant → photo de toute la bibliothèque.
3. **Recherche « Contenu »** : `applyContentSearchRankingIfNeeded`
   (`AppModel.swift:3950`) remplace l'ordre par le classement et limite la
   liste à la fenêtre d'affichage (200, puis « Afficher 200 de plus »).
4. **Publication** : `displayedPhotos`, `browseEntries` et `selection` sont
   `@Published`. Toute publication de l'un des sous-modèles relayés réévalue
   aussi les vues qui observent `AppModel`.

### 2.2 Liste → grille → cellules

1. `PhotoArea.body` (`PhotoArea.swift`) construit `PhotoGrid` avec
   `displayedPhotos`, `decisions`, `displayedRatingKeys`, `coupleIdentities`
   (recalculé en O(N) à chaque évaluation, `AppModel.swift:1134`) et la
   sélection. En mode « Contenu », la même pile ajoute l'opacité 0,55 du
   résultat faible, une superposition et le pied « Afficher 200 de plus ».
2. `PhotoGrid.updateNSView` appelle `PhotoGridView.apply(_:)` à **chaque**
   évaluation (`PhotoGridView.swift:125`) : présentation, décisions et notes,
   diff `GridUpdatePlan` si la liste change, sélection, focus, rapport des
   photos visibles, ancre.
3. `NSCollectionView` + `NSCollectionViewFlowLayout`. Le délégué fournit
   `sizeForItemAt` (`PhotoGridView.swift:457`) alors que toutes les cellules
   ont la même taille.
4. Cellules `PhotoItem` / `PhotoListItem` (`PhotoGridCells.swift`) : vues à
   calques, image dans `imageLayer.contents`, coins arrondis, pastille, bande
   d'étoiles (5 `NSImageView`), nom (`NSTextField`), infobulle, libellé
   d'accessibilité. `configure` calcule la clé de cache (SHA-256) et consulte
   la mémoire sous verrou ; `willDisplay` lance le chargement ;
   `didEndDisplaying` l'annule.

### 2.3 Miniatures

`ThumbnailLoader.load` (`CullingMedia/ThumbnailLoader.swift:81`) : mémoire,
sinon file `ConcurrencyLimiter` (4, FIFO), puis JPEG du cache disque, sinon
décodage de l'original à 512 px, réencodage JPEG 0,8 et écriture dans le
cache. Le magasin `ThumbnailDiskIndex` partage un verrou, une file série de
maintenance et un index JSON de récence. Budgets : 256 Mio en mémoire, 1 Gio
sur disque (031). La vue agrandie et l'aperçu de l'inspecteur lisent leur
image provisoire par le même `load` et la même file.

### 2.4 Après une interaction

Décision, note ou sélection : le modèle publie, la fenêtre se réévalue,
`apply` compare les dictionnaires et ne repeint que les cellules visibles
changées. La 090 a ramené le clic sur une étoile à 29 ms et le plus long
blocage à 80 ms à 81 102 photos, fenêtre affichée (**Réel**). L'essai
`@Observable` a montré que ce blocage vient du travail du modèle après le
clic, pas des redessins (audit 06, §7).

---

## 3. Hotspots priorisés

Classement par effet utilisateur probable, puis par niveau de preuve. Les
coûts « Micro » viennent du §5 ; ils isolent un mécanisme et ne sont pas des
temps de l'application.

| # | Zone | Fichiers et symboles | Mécanisme | Effet utilisateur | Preuve |
|---|---|---|---|---|---|
| H1 | Remesure de la fenêtre au défilement | `MediaHubCullingApp.swift:34-38` (`Window` sans `windowResizability` : taille minimale probablement dérivée du contenu, cohérent avec la trace 057 `minSize()`, à confirmer), `AppWindowRoot` `.frame(minWidth:1020,minHeight:640)` ; vues de `ContentSearchStatusLine.swift` (deux `GeometryReader`, deux préférences de largeur, `@State` de largeur, `onChange(of: actions)` qui remet `inlineWidth` à 0, popovers, `ViewThatFits` du bandeau faible), `PhotoArea.swift` (pied sous la grille, opacité, superposition) | Chaque rangée qui apparaît relance la mesure SwiftUI de toute la fenêtre (057). Le coût dépend de ce qui est monté : plus d'éléments en « Contenu ». | Saccades par rangée en « Contenu », dans les deux sens, même vignettes en mémoire | **Réel** (057, avant correction : 27 images > 32 ms, flush 34-36 ms par rangée) ; persistance après 057 : **Hypothèse** |
| H2 | Relais de largeur du champ de la barre d'outils (096) | `ToolbarSearchFieldWidth.swift` : `RelayView.layout()` → `schedule()` → `measure()` → `titles(in:)` parcourt **tout** l'arbre de vues de la fenêtre ; pour chaque `NSTextField` (dont le nom de chaque cellule de la grille), `isTitle` remonte les ancêtres avec `String(describing: type(of:))` | Travail proportionnel au nombre de vues de la fenêtre à chaque mise en page de l'élément de barre | Coût ajouté à chaque passe de mise en page de la fenêtre, donc potentiellement à chaque rangée | **Code** ; fréquence réelle : **Hypothèse** |
| H3 | Publications de l'analyse sémantique | `SemanticIndexer+Workers.swift:258-259, 368-369` (`progress` + `publish` par photo), `SemanticSearchSession.publish` (`status` `@Published`), relais `AppModel.swift:474`, `semanticSessionDidRecord` | Deux publications par photo traitée, chacune réévalue toute la fenêtre et réapplique la grille ; en « Contenu », le texte de la ligne d'état change aussi, ce qui remet en page la ligne et la fenêtre | Fil principal occupé pendant toute l'analyse ; saccades plus marquées en « Contenu » | **Code** ; coût : **Hypothèse** |
| H4 | Index JSON du cache réécrit par vignette | `ThumbnailDiskIndex.storeJPEG` appelle `persistIndex()` deux fois (`:246`, `:286`) ; `persistIndexOnQueue` sérialise toutes les entrées ; `load` appelle `ensureAdopted()` qui fait `maintenanceQueue.sync` à chaque chargement (`ThumbnailLoader.swift:90`) | 12 ms par écriture à l'état réel (11 689 entrées), 20 ms au plafond (18 500) ; deux par vignette, sur une file série que tous les chargements attendent. **Débit théorique estimé** à partir de la micro-mesure : environ 25 à 40 vignettes produites par seconde au plus, quel que soit le nombre de décodeurs. **Débit observé dans l'application : non mesuré** (objet de G1). 1,3 à 2 Mio écrits deux fois pour une vignette de 58 Kio | Vignettes lentes à apparaître à froid ; écran rempli en une à deux secondes même sur SSD rapide | **Code** + **Micro** + **Réel** (taille de l'index) |
| H5 | Verrou du cache pris par le fil principal | `GridCellContent.showCachedImage` → `memoryImage` (verrou) ; même verrou tenu pendant la construction de l'index (1,7 à 3 ms, deux fois par vignette produite) et pendant `retain` (copie et tri de toute la mémoire, 0,16 à 0,37 ms) | Attente du fil principal pendant la configuration d'une cellule quand des vignettes sont produites | Petits à-coups au premier passage sur des rangées froides | **Code** + **Micro** ; attente réelle : **Hypothèse** |
| H6 | Recherche linéaire par changement | `PhotoGridView.refreshDecisionBadges` / `refreshNoteBands` (`:236-259`) : `photos.firstIndex` pour **chaque** identifiant changé, avant de savoir si la cellule est visible | O(changés × N) : 0,26 s pour 10 000 changements à 100 000 photos, 1,4 s à 500 000 | Gel après une décision de groupe, une relecture des étiquettes digiKam ou des notes, l'arrivée de l'index des notes | **Code** + **Micro** |
| H7 | Recherche linéaire à chaque pas de défilement | `PhotoGridView.reflectScrolledClipView` → `scrollKeeper.capture()` → `readScrollAnchor()` → `primaryItemIndex` = `photos.firstIndex` (`PhotoGridView+Layout.swift:40`), alors que `indexByID` existe | Jusqu'à 0,37 ms par événement à 500 000 avec une principale | Charge fixe ajoutée à chaque pas en mode « Nom » sur très grande bibliothèque | **Code** + **Micro** |
| H8 | Taille demandée pour chaque élément | Délégué `sizeForItemAt` ; `restoreScroll` appelle `invalidateLayout()` complet (`PhotoGridView+Layout.swift:160`) à chaque transition de largeur, y compris à chaque image d'un redimensionnement en direct (`resizeSubviews` puis `layout`) | 18 ms à 100 000, 84 à 92 ms à 500 000 par invalidation complète, contre environ 2 ms avec une taille fixe ; ouverture 105 ms contre 1,3 ms à 500 000 | Redimensionnement saccadé, inspecteur ou barre latérale lents à basculer, ouverture plus lente | **Code** + **Micro** |
| H9 | Projection complète sur le fil principal | `recomputeDisplayedPhotos` : `LibraryProjection.base`, `Dictionary(uniqueKeysWithValues:)` de toute la bibliothèque, lecture SQLite des couples | 31 ms pour le seul dictionnaire et 28 ms pour un tri par chemin à 500 000 ; appelé à chaque changement de photos, filtre ou portée | Latence des filtres, de la découverte et des relectures, proportionnelle à N | **Code** + **Micro** (composants) ; total : **Hypothèse** |
| H10 | File de décodage | `ConcurrencyLimiter` (`WorkScheduler.swift:78`) : FIFO, attente non annulable, `removeFirst` en O(n) ; aperçu et vue agrandie dans la même file | Après un défilement rapide, les rangées visibles attendent la vidange des demandes déjà annulées ; l'aperçu de la sélection attend derrière la grille | Délai d'apparition à l'arrêt du geste, aperçu lent | **Code** ; coût : **Hypothèse** |
| H11 | Capacité du cache disque | `ThumbnailCacheBudget.initial` : 1 Gio ; vignette moyenne réelle 57,5 Kio | Environ 18 500 vignettes, soit 23 % de « Librairie » et 3,7 % d'une bibliothèque de 500 000 ; parcourir la bibliothèque évince sans cesse | Retour aux originaux (et à H4) sur toute zone peu visitée, notamment les résultats « Contenu », dispersés dans la bibliothèque | **Réel** (taille du cache) + **Code** |
| H12 | Publications globales | Relais `objectWillChange` d'environ 30 sous-modèles ; `coupleIdentities` recalculé à chaque évaluation | Toute publication réévalue la fenêtre et réapplique la grille | Charge de fond, aggravée par H3 | **Code** ; coût : audit 06 §7 (essai `@Observable`) |
| H13 | Pas de préchargement | `prefetchDataSource` (macOS 10.13) inutilisé | Les vignettes ne sont demandées qu'à l'affichage | Cellules vides à l'entrée dans l'écran, à vitesse de défilement élevée | **Code** |
| H14 | Coûts fixes par cellule | `cacheKey` : SHA-256 + 32 `String(format:)`, 18 µs, calculée deux fois ; `NoteBandView.show` recrée 5 images de symbole ; infobulle et libellé d'accessibilité à chaque configuration | Fraction de milliseconde par rangée | Faible | **Code** + **Micro** |
| H15 | Bundle de langue recherché à chaque texte (ajouté par G1) | `L10n.localeBundle` : `path(forResource:ofType:)` puis `Bundle(path:)` à chaque appel de `L10n.text` | 3 à 4 % du fil principal pendant les réévaluations répétées | Faible à moyen, s'ajoute à H3 et H12 | **Code** + mesure du banc 099 (profil) |

**Non retenu comme frein, à ce stade** : décodage hors fil principal (le
`Task` de la cellule hérite de l'acteur principal, mais `load` est `async`
non isolé en mode de langage Swift 5 et s'exécute hors de lui) ; vignettes
décodées à l'avance ; diff `GridUpdatePlan` (10,4 ms à 50 000, 012) ;
`Array ==` et `Dictionary ==` à stockage identique, qui s'arrêtent tout de
suite.

---

## 4. Le symptôme « Nom fluide, Contenu saccadé »

### 4.1 Ce qui diffère réellement entre les deux parcours

| Aspect | « Nom » | « Contenu » |
|---|---|---|
| Liste affichée | Toute la bibliothèque filtrée (jusqu'à N) | Fenêtre de 200, puis 400… dans l'ordre du classement |
| Cellules, identité, réutilisation | `PhotoItem`, identité = position, mêmes chemins | Identiques |
| Coûts proportionnels à N dans la grille (H6, H7, `coupleIdentities`) | Pleins | Faibles (≤ 200·k) |
| Vues SwiftUI montées autour de la grille | En-tête, puces | En plus : ligne d'état (deux `GeometryReader`, préférences, `@State` de largeur, popovers), en-tête de résultat, bandeau faible (`ViewThatFits`), pied sous la grille dans la même pile, superposition, opacité 0,55 si faible |
| Publications pendant le geste | Celles de l'analyse si elle tourne | Mêmes, plus l'interrogation du corpus, et un texte d'état qui change avec la progression |
| Localité des vignettes | Rangées voisines, souvent déjà dans le cache disque | Photos dispersées dans toute la bibliothèque, plus souvent hors cache (H11) |

La liste « Contenu » est plus **petite** : ce qui la rend plus lente n'est donc
ni la virtualisation ni un coût proportionnel au nombre de résultats. Ce qui
la distingue est ce qui entoure la grille, ce qui publie pendant le geste, et
la localité des vignettes.

### 4.2 Ce qui est établi

- 2026-12-14, Release, vraie fenêtre, « Librairie », résultat stabilisé,
  index au repos : avant correction, 27 images au-delà de 32 ms par passage en
  « Contenu », 0 en « Nom » ; une rangée = un arrêt d'environ 35 ms dans le
  flush ; cause : mesure des deux branches d'un `ViewThatFits` contenant un
  menu AppKit qui se réinvalidait en boucle. Après correction : 0 image
  au-delà de 32 ms dans les deux modes (057, `verification.md`). Ces chiffres
  décrivent la version instrumentée de l'époque.
- Le mécanisme racine (rangée → mise en page de la fenêtre → mesure SwiftUI
  de toute la fenêtre) n'a pas été supprimé, seulement rendu peu coûteux.

### 4.3 Hypothèses, de la plus à la moins probable

1. **Régression du mécanisme 057 (H1).** Depuis le 14/12 : ligne d'état
   réorganisée (mesure par préférences et `@State`), barre d'outils native et
   relais de largeur (096, H2), dates dans la recherche (097), contrôle
   segmenté personnalisé (`519bef1`). Une seule vue chère à mesurer suffit à
   recréer l'à-coup par rangée. *Départage* : Time Profiler pendant un
   aller-retour réchauffé ; chercher `NSHostingView.layout`, la taille
   minimale, `GeometryReader`, `RelayView.measure` par rangée ; retirer une
   vue à la fois dans une copie jetable.
2. **Analyse sémantique en cours pendant le geste (H3).** Si l'analyse
   tourne, chaque photo traitée publie deux fois ; en « Contenu », le texte de
   la ligne d'état change à chaque fois et l'action peut changer, ce qui remet
   `inlineWidth` à 0 et relance une mesure cachée. La 057 a mesuré « index au
   repos » : ce cas n'a jamais été mesuré. *Départage* : même geste, analyse
   en pause puis active, dans les deux modes.
3. **Vignettes froides plus fréquentes en « Contenu » (H4, H5, H11).** Les
   résultats sont dispersés ; au premier passage, beaucoup viennent des
   originaux, ce qui déclenche la réécriture de l'index et la prise du verrou
   par le fil principal. Effet attendu : surtout le premier passage, et un
   « lent » perçu (cellules vides) plus qu'une saccade. *Départage* : premier
   passage contre passages suivants ; compteurs succès mémoire / disque /
   original.
4. **Opacité de groupe du résultat faible.** `.opacity(0.55)` sur toute la
   grille peut imposer une composition hors écran à chaque image. Jamais
   mesuré (réserve de la 057). *Départage* : requête faible contre requête
   nette.
5. **Peu probable** : cellules, identité, réutilisation, décodage (identiques
   dans les deux modes).

---

## 5. Mesures réalisées pour cette analyse

Aucune donnée utilisateur n'a été modifiée. Aucun original n'a été lu. Le
seul accès aux données réelles est une lecture des métadonnées du dossier de
cache de vignettes (nombre, taille).

**Machine** : Apple M5 Pro (18 cœurs), 64 Go, macOS 26.7.3, Swift 6.4.4 en
`-O`. Originaux sur SSD externe PCIe. Mesures synthétiques, médianes de 3 à 5
passes, machine non isolée. Sources jetables dans le dossier temporaire de la
session (`bench/benchA.swift`, `benchB.swift`, `benchC.swift`) ; la slice G1
remplace ces scripts par un banc dans le dépôt.

**Réel, lecture seule** : cache de vignettes de l'application installée :
11 689 vignettes, 672 Mo, `recency-index.json` de 1,43 Mo. Taille moyenne
57,5 Kio, donc environ 18 500 vignettes sous le plafond de 1 Gio.

**A. Mécanismes du cache et coûts en N** (copies fidèles du code, hors
application) :

| Mesure | Résultat |
|---|---|
| `cacheKey` (SHA-256 + `String(format:)`) | 18 µs par appel |
| Réécriture de l'index (payload + JSON trié + écriture), 1 000 / 11 689 / 18 500 / 50 000 entrées | 1,2 / **12,1** / **20,3** / 61,8 ms |
| dont construction sous verrou | 0,14 / 1,7 / 3,0 / 8,3 ms |
| `retain` (copie + tri de la mémoire), 340 / 700 images | 0,16 / 0,37 ms par appel |
| `coupleIdentities`, N = 10k / 100k / 500k | 0,006 / 0,056 / 0,28 ms |
| `firstIndex` pire cas, N = 10k / 100k / 500k | 0,005 / 0,053 / 0,37 ms |
| Dictionnaire identifiant → photo, N = 10k / 100k / 500k | 0,3 / 4,8 / 31 ms |
| Tri par chemin, N = 10k / 100k / 500k | 0,5 / 5,7 / 28 ms |

**B. `NSCollectionView` + `NSCollectionViewFlowLayout`**, fenêtre hors écran
1 445 × 752, cellules vides, sans image :

| N | Taille | Ouverture | Invalidation complète (comme `restoreScroll`) | Pas de défilement p50 / p95 |
|---|---|---|---|---|
| 10 000 | délégué | 4,2 ms | 2,0 ms | 0,11 / 0,16 ms |
| 10 000 | fixe | 1,4 ms | 0,6 ms | 0,11 / 0,17 ms |
| 100 000 | délégué | 18,6 ms | **17-19 ms** | 0,23 / 0,29 ms |
| 100 000 | fixe | 1,5 ms | 0,7-0,9 ms | 0,22 / 0,28 ms |
| 500 000 | délégué | 105 ms | **84-92 ms** | 0,67 / 0,73 ms |
| 500 000 | fixe | 1,3 ms | 2,3 ms | 0,66 / 0,73 ms |

Un redimensionnement sans invalidation complète ne rappelle pas le délégué
(1 à 2 ms) ; c'est l'`invalidateLayout()` de l'application qui coûte.

**C. Recherche linéaire par changement** (`refreshDecisionBadges`,
`refreshNoteBands`) :

| N | Changés | Temps |
|---|---|---|
| 10 000 | 1 000 | 2,4 ms |
| 100 000 | 1 000 | 28 ms |
| 100 000 | 10 000 | **260 ms** |
| 500 000 | 10 000 | **1 400 ms** |

**Non mesuré, et pourquoi.** Défilement de l'application fenêtre affichée,
« Nom » contre « Contenu », mémoire en longue session, efficacité réelle des
caches, ouverture à froid. Ces mesures demandent soit l'application sur la
bibliothèque réelle avec des gestes faits par une personne (session non
interactive ici), soit un banc fenêtre affichée qui n'existe plus depuis la
057. Elles sont l'objet de G1.

---

## 6. Protocole de mesure reproductible

### 6.1 Deux bancs complémentaires

**Banc synthétique, fenêtre affichée (dans le dépôt, opt-in).** Même patron
que `StarClickMeasureTests` : `CULLING_MEASURE_TESTS=1`, `swift test -c
release -Xswiftc -enable-testing`, `AppWindowRoot` hébergé dans une vraie
fenêtre, catalogue et cache dans un dossier temporaire (principe VI).

- Tailles : 10 000, 100 000, 500 000 entrées. Deux populations distinctes,
  rapportées séparément :
  - des **entrées volontairement sans fichier**, qui ne servent qu'à donner
    au catalogue et aux listes leur taille ; elles sont placées hors de la
    zone parcourue et ne doivent produire aucune demande de miniature ;
  - des **photos réelles** (JPEG fabriqués, quelques centaines), placées dans
    la zone parcourue : ce sont les seules demandes de miniatures mesurées.
  Le banc vérifie et rapporte qu'aucune demande ne vise une entrée sans
  fichier.
- Modes : « Nom », et « Contenu » par `ContentSearchTestSupport.
  attachDeterministicContentSearch` (déjà utilisé par
  `ContentSearchGridTests`), résultat net et résultat faible.
- Défilement piloté à vitesse constante (par exemple 1 600 pt/s, comme la
  057) par un minuteur d'affichage, sur 8 hauteurs de vue, aller-retour, deux
  passages.
- États : analyse au repos, analyse simulée en cours (publications de
  progression à cadence réelle), cache froid (dossier de cache vide), tiède
  (disque seul), chaud (mémoire).
- Limite : les images synthétiques ne représentent ni la variété des formats
  ni les temps de lecture réels ; 500 000 n'existe qu'en synthétique.

**Banc réel, guidé (application Release installée, gestes faits par
l'auteur).** Bibliothèques « Librairie » (81 102) et « Librairie_Amateur »
(12 374). Seul banc représentatif des formats, des disques et du classement
réel. L'application ne fait que lire les originaux ; le catalogue privé reçoit
ses écritures habituelles de navigation.

1. `./Scripts/install-app.sh`, fenêtre 1 445 × 752, vignettes 208 × 192 (comme
   la 057). Écran allumé pendant toute la mesure (`caffeinate -d -i`), et
   vérifié après coup avec `pmset -g log | grep "Display is turned"` : un
   écran éteint fausse les bancs fenêtre affichée.
2. Enregistrement :
   `xcrun xctrace record --template 'Animation Hitches' --attach MediaHubCulling --time-limit 60s --output <dossier>`,
   puis la même chose avec `Time Profiler`, `SwiftUI`, `Allocations` et
   `File Activity`.
3. Scénarios, chacun en « Nom » puis en « Contenu » (même requête et même
   nombre de résultats visibles, résultat stabilisé) : aller-retour lent et
   rapide, changement de sens, deux passages ; avec l'analyse au repos puis en
   cours ; redimensionnement de la fenêtre, ouverture et fermeture de
   l'inspecteur ; décision de groupe sur une sélection de 1 000 photos ;
   ouverture de la bibliothèque après relance.
4. Cache froid sans toucher aux données de l'auteur : environnement isolé
   seulement (`./Scripts/run-app.sh --isolated` : autre identifiant, donc
   conteneur, catalogue et cache de vignettes vides ; la bibliothèque y est
   ajoutée à nouveau). Ni `sudo purge`, ni vidage du cache habituel. Le cache
   système de fichiers des originaux n'est froid qu'après un redémarrage ;
   sinon il est rapporté comme « tiède ». Les trois caches (mémoire de
   l'application, vignettes sur disque, système de fichiers) sont toujours
   nommés séparément.

### 6.2 Points d'instrumentation à ajouter (G1)

Des intervalles `OSSignposter` (catégorie « Grid ») sans effet sur le
comportement : `PhotoGridView.apply` et ses étapes, `GridUpdatePlan.make`,
`recomputeDisplayedPhotos`, configuration d'une cellule, chaque étape de
`ThumbnailLoader.load` (attente de file, mémoire, disque, original, écriture),
attente du verrou du cache, réécriture de l'index, `RelayView.measure`. Des
compteurs : succès mémoire / disque / original, demandes annulées en file,
publications d'`AppModel` par seconde.

### 6.3 Métriques

| Famille | Métrique |
|---|---|
| Fluidité du défilement | Intervalles entre images : nombre au-delà de 2 périodes de rafraîchissement, p95, max (à 120 Hz : 16,7 ms ; repère 057 : `over32`) ; temps du flush d'affichage ; « Hitches » d'Instruments |
| Fil principal | Plus long blocage et temps occupé (ticker des 089/090) pendant le geste |
| Apparition des vignettes | Part des cellules avec image au moment de leur affichage ; délai entre l'affichage d'une cellule et son image (p50, p95), séparément mémoire / disque / original ; temps pour remplir l'écran après l'arrêt du geste |
| Ouverture | Délai entre le choix de la bibliothèque et la première rangée d'images visibles |
| Interaction | Clic étoile, décision, sélection : délai jusqu'au premier dessin (banc 089/090) |
| Redimensionnement | Durée des images pendant un redimensionnement en direct ; bascule de l'inspecteur |
| Mémoire | Empreinte physique du processus (`phys_footprint`) au repos, après 10 minutes de défilement, après 30 minutes ; octets décodés comptés par le cache |
| Disque | Octets lus (originaux, cache) et écrits (cache, index) par vignette affichée |

La fluidité (images régulières) et l'apparition des vignettes (images vides
qui se remplissent) sont toujours rapportées séparément.

### 6.4 Objectifs proposés

**Provisoires.** Tous les chiffres de cette section, et les critères chiffrés
des slices du §8, restent provisoires jusqu'aux mesures reproductibles de
G1. G1 les confirme ou les corrige ; aucune slice ne les utilise comme
critère d'acceptation avant. Aucune équivalence avec un
autre logiciel n'est revendiquée sans comparaison faite sur le même banc et
la même bibliothèque.

| Objectif | Cible proposée |
|---|---|
| Défilement réchauffé, « Nom » et « Contenu », 81 102 photos | 0 image au-delà de 2 périodes ; p95 ≤ 1 période + 2 ms ; « Contenu » au même niveau que « Nom » |
| Défilement, analyse en cours | Même cible que réchauffé |
| Premier passage, cache disque chaud | Écran rempli ≤ 150 ms après l'arrêt du geste |
| Premier passage, originaux (SSD externe) | Écran d'environ 30 vignettes rempli ≤ 1 s ; jamais de blocage du fil principal > 16 ms dû au cache |
| Interaction (clic, décision) | ≤ 50 ms jusqu'au premier dessin (déjà tenu pour le clic, 090) ; plus long blocage ≤ 50 ms |
| Décision de groupe 1 000 photos | Pas de blocage > 100 ms |
| Redimensionnement en direct | Aucune image > 2 périodes à 81 102 ; ≤ 5 ms par invalidation à 500 000 synthétiques |
| Ouverture | Première rangée d'images ≤ 1 s à 81 102, cache tiède |
| Mémoire | Octets décodés ≤ 256 Mio (déjà borné) ; empreinte stable à ± 10 % entre 10 et 30 minutes |

---

## 7. Le moteur de grille peut-il atteindre ces objectifs ?

Probablement, mais ce n'est pas démontré pour toute la chaîne. Le résultat
synthétique est encourageant : le pas de défilement de `NSCollectionView`,
cellules vides et fenêtre hors écran, reste sous la milliseconde jusqu'à
500 000 éléments ; les
coûts proportionnels à N viennent du délégué de taille et de l'invalidation
complète (H8), qu'une taille fixe supprime sans changer de moteur. Les autres
freins (H1 à H7, H9 à H13) sont extérieurs à la grille.

Alternatives envisagées, aucune n'est recommandée maintenant :

- **Disposition personnalisée (`NSCollectionViewLayout`)** calculant les cadres
  arithmétiquement : utile seulement si la taille fixe du flow layout (G6) ne
  tient pas les cibles à 500 000. Coût contenu (une classe), comparable sur le
  même banc.
- **Grille sur calques dessinée à la main** ou **`LazyVGrid` SwiftUI** : aucun
  blocage observé ne le justifie ; perte de la sélection, du clavier, de
  l'accessibilité et du glisser déjà livrés.

Si une alternative est un jour proposée, la comparaison se fait sur le banc
synthétique de G1, mêmes données, même fenêtre, mêmes métriques, en prototype
jetable avant toute migration.

---

## 8. Plan en slices

Les numéros définitifs (à partir de 099) sont donnés à la spécification.
Ordre : impact utilisateur, confiance, risque, dépendances. Chaque slice
mesure avant et après sur le banc de G1 (principe VIII) et ne mêle pas de
changement fonctionnel ou visuel. Les critères chiffrés ci-dessous sont
provisoires (§6.4).

### G1 — Banc de fluidité de la galerie et diagnostic « Contenu »

- **Problème / bénéfice** : aucune mesure de défilement depuis la 057 ; le
  symptôme « Contenu » est de nouveau rapporté sans cause établie. Bénéfice :
  une mesure de référence, réutilisable par toutes les slices suivantes, et la
  cause du symptôme.
- **Preuves** : §4 ; banc 057 non conservé.
- **Périmètre** : `Tests/MediaHubCullingTests` (nouveau banc opt-in, fenêtre
  affichée) ; intervalles `OSSignposter` et compteurs du §6.2 dans
  `PhotoGridView`, `ThumbnailLoader`, `ThumbnailDiskIndex`, `AppModel`
  (journalisation seulement) ; compte rendu `measures-before.md` ; trace
  Instruments sur « Librairie » faite avec l'auteur.
- **Approche** : banc décrit au §6.1 ; mesures M0 « Nom » / « Contenu » ×
  analyse au repos / en cours × premier passage / suivants × net / faible ;
  puis départage des hypothèses du §4.3, si besoin en retirant une vue à la
  fois dans une copie jetable.
- **Dépendances / risques** : aucune dépendance. Risque : signposts qui
  coûtent eux-mêmes ; les désactiver hors mesure, et le vérifier.
- **Tests** : aucun test de durée ; le banc ne s'exécute qu'en opt-in. Les
  suites existantes passent inchangées.
- **Critères** : M0 publiées pour 10 000, 100 000, 500 000 synthétiques et
  pour « Librairie » ; une cause du symptôme « Contenu » démontrée par trace
  (ou les hypothèses écartées par mesure) ; objectifs du §6.4 confirmés ou
  corrigés.

### G2 — Défilement « Contenu » au niveau de « Nom »

- **Problème / bénéfice** : le défaut rapporté.
- **Preuves** : celles de G1 (préalable obligatoire).
- **Périmètre probable** : la vue que G1 désigne (ligne d'état, relais de
  largeur, pied, opacité), ou l'isolement de la grille vis-à-vis de la mesure
  de taille minimale de la fenêtre.
- **Approche et alternatives (ouvertes jusqu'à G1)** : (a) rendre la vue
  fautive bon marché à mesurer (largeurs calculées sans `GeometryReader` ni
  `@State` de mesure, pas de remise à 0 à chaque changement d'action) ;
  (b) empêcher qu'une rangée provoque une mesure de toute la fenêtre (taille
  minimale fixée par la fenêtre plutôt que dérivée du contenu, ou frontière de
  mise en page autour de la grille) ; (c) ne remesurer le relais de la barre
  qu'à un changement de largeur de fenêtre ou de titre, et limiter son
  parcours à la barre d'outils. (b) traite la cause commune ; (a) et (c) sont
  plus locaux.
- **Risques** : ancrage de largeur (055), disposition de la barre d'outils
  (096), tailles minimales de fenêtre. Tests à garder :
  `ContentSearchStatusLineLayoutTests`, `HeaderCompactLayoutTests`,
  `GridAnchorHostedTests`, tests de la barre d'outils 096.
- **Critères** : « Contenu » réchauffé : 0 image au-delà de 2 périodes, dans
  les deux sens, analyse au repos **et** en cours ; « Nom » non dégradé ;
  ligne d'état, pagination, résultat faible et ancrage inchangés (FR de la
  057 repris).

### G3 — Mises à jour ciblées de la grille

- **Problème / bénéfice** : H6, H7. Gel après une décision de groupe ou une
  relecture massive ; charge fixe au défilement.
- **Preuves** : **Code** + **Micro** (§5 C et A).
- **Périmètre** : `PhotoGridView.refreshDecisionBadges`,
  `refreshNoteBands`, `primaryItemIndex` ; `AppModel.coupleIdentities` gardé
  en mémoire avec `browseEntries`.
- **Approche** : n'examiner que les cellules **visibles** (au plus quelques
  dizaines) et lire leur identifiant, au lieu de chercher chaque identifiant
  changé ; position de la principale par `indexByID`. Alternative : garder
  l'itération sur les changés mais par `indexByID` (O(changés)).
- **Risques** : pastille ou bande non repeinte (couvert par `DecisionGridTests`,
  `StarGridTests`, `DecisionMarkGridTests`, compteurs `decisionUpdateCount`,
  `noteUpdateCount`). Ajouter un test : 10 000 décisions changées, seules les
  cellules visibles concernées sont repeintes.
- **Mesure / critères** : décision de groupe de 10 000 photos à 100 000 et
  500 000 synthétiques : plus long blocage dû à `apply` < 16 ms (aujourd'hui
  260 ms et 1,4 s pour la seule recherche) ; défilement « Nom » à 500 000 non
  dégradé.

### G4 — Débit du cache de vignettes à froid

- **Problème / bénéfice** : H4, H5, H14. Vignettes lentes à apparaître hors
  cache ; à-coups au premier passage.
- **Preuves** : **Code** + **Micro** + taille réelle de l'index.
- **Périmètre** : `ThumbnailDiskIndex`, `ThumbnailLoader`,
  `ThumbnailRequest.cacheKey`, `GridCellContent`.
- **Approche** : persistance de l'index différée et regroupée (au plus une
  fois toutes les quelques secondes, et à la fermeture), hors du chemin du
  chargement ; plus de `maintenanceQueue.sync` dans `load` une fois l'adoption
  faite ; construction du payload hors du verrou (copie instantanée puis
  sérialisation) ; éviction mémoire par liste de récence plutôt que tri complet
  à chaque `retain` ; clé calculée une fois par demande (gardée dans
  `ThumbnailRequest`). Alternatives : index en SQLite dans le dossier de cache
  (plus lourd) ; abandon de l'index au profit de la date du fichier (lit le
  dossier, refusé par la 031).
- **Risques** : règles de la 031 (budget, épingles, obstacles, reprise après
  arrêt brutal). Tests à garder : toute la suite du cache 031
  (`ThumbnailCache*`, `echecs-preexistants.md`) ; ajouter : arrêt entre deux
  persistances, index en retard de quelques entrées, budget toujours tenu.
- **Mesure / critères** : banc froid, 2 000 vrais JPEG : vignettes produites
  par seconde (aujourd'hui plafonnées vers 25-40 par la file série) au moins
  × 3 ; aucune attente du verrou > 1 ms sur le fil principal ; octets écrits
  par vignette ≤ 1,2 × sa taille.

### G5 — Priorité au visible dans la file de décodage

- **Problème / bénéfice** : H10, H13. Rangées visibles servies après la
  vidange d'anciennes demandes ; aperçu de l'inspecteur en attente ; cellules
  vides à l'entrée d'écran.
- **Preuves** : **Code** ; à chiffrer par G1 (délai d'image après un geste
  rapide).
- **Périmètre** : `ConcurrencyLimiter` (ou une file propre aux vignettes),
  `ThumbnailLoader`, `PhotoGridView` (`prefetchDataSource`), `PreviewController`.
- **Objectif** : le décodeur ne travaille que pour des demandes **encore
  utiles** : cellule visible, rangée sur le point de l'être, aperçu ou vue
  agrandie de la sélection. Une demande devenue inutile (cellule sortie de
  l'écran, sélection changée) ne consomme plus de décodage. Aucune demande
  utile n'attend indéfiniment (prévention de la famine), et une demande
  visible n'attend pas derrière des demandes inutiles.
- **Approche** : à choisir après la mesure de G1, sans ordre de service fixé
  d'avance. Pistes : retrait immédiat d'une demande annulée ; distinction
  visible / préchargée / aperçu ; préchargement borné dans le sens du geste,
  retiré dès qu'il n'est plus attendu ; ancienneté prise en compte pour
  éviter la famine.
- **Risques** : famine, mémoire du préchargement (rester sous le budget 031),
  concurrence avec l'analyse sémantique sur le même disque. Tests :
  annulation (`PhotoListItem.cancelledLoads`), aucune demande utile laissée
  sans réponse, pas de décodage pour une photo indisponible.
- **Mesure / critères (provisoires)** : décodages lancés pour des demandes
  déjà inutiles, proches de zéro ; délai d'image des cellules visibles après
  un défilement rapide, réduit ; plus longue attente d'une demande utile,
  bornée.

### G6 — Disposition sans requête par élément

- **Problème / bénéfice** : H8. Redimensionnement, bascule de l'inspecteur et
  ouverture en O(N).
- **Preuves** : **Code** + **Micro** (§5 B).
- **Périmètre** : `PhotoGridView` (délégué de taille), `GridFlowLayout`,
  `GridScrollKeeper` / `restoreScroll`.
- **Approche** : `itemSize` du flow layout posé à chaque changement de largeur
  ou de mode, délégué de taille retiré ; invalidation ciblée au lieu
  d'`invalidateLayout()` complet ; au besoin, une seule restauration par
  redimensionnement en direct. Alternative si insuffisant : disposition
  personnalisée (§7), en prototype comparé.
- **Risques** : ancrage de largeur (055), mode liste, noms sous les vignettes.
  Tests : `GridAnchorTests`, `GridAnchorHostedTests`, `GridScrollTests`,
  `LibraryListTests`, `LibraryPresentationGridTests`.
- **Mesure / critères** : invalidation ≤ 5 ms à 500 000 ; redimensionnement en
  direct sans image au-delà de 2 périodes à 81 102 ; ancrage inchangé.

### G7 — Publications de fond regroupées, grille isolée des publications sans rapport

- **Problème / bénéfice** : H3, H12. Le fil principal suit la cadence de
  l'analyse et de tout sous-modèle.
- **Preuves** : **Code** ; coût à chiffrer par G1 (publications par seconde,
  temps par réévaluation).
- **Périmètre** : `SemanticSearchSession` (progression), relais
  `objectWillChange` d'`AppModel`, `PhotoArea` / `PhotoGrid`.
- **Approche** : progression publiée au plus à quelques hertz, sans perte de
  l'état final ; une seule publication pour `progress` et `publish` ;
  entrées de la grille fournies par un petit objet observé dédié, qui ne
  publie que si l'une d'elles change. Alternative : `@Observable` complet,
  écarté pour l'instant (audit 06, §7 : coût d'une slice entière, gain
  mesuré limité au clic).
- **Risques** : affichages qui dépendaient d'un rafraîchissement accidentel
  (constat de l'essai `@Observable`) ; ordre des publications dans les tests
  (`ScopeTransition*`, `StarClickDisplayModelTests`).
- **Mesure / critères** : pendant l'analyse, publications d'`AppModel` ≤ 10 par
  seconde ; défilement pendant l'analyse au niveau du défilement au repos.

### G8 — Projection hors du fil principal pour les très grandes bibliothèques

- **Problème / bénéfice** : H9. Filtres, découverte et relectures dont le
  coût croît avec N sur le fil principal.
- **Preuves** : composants **Micro** ; total à mesurer par G1 à 500 000.
- **Périmètre** : `recomputeDisplayedPhotos`, `LibraryProjection`,
  `CapturePairBrowsing.reload` (lecture SQLite sur le fil principal).
- **Approche** : calcul sur une tâche avec jeton de génération (un résultat
  périmé ne s'applique pas, principe VIII) ; lecture des couples hors du fil
  principal ; dictionnaire identifiant → photo réutilisé tant que la liste ne
  change pas. Alternative : projection incrémentale (plus risquée).
- **Risques** : élevé. Sélection, ancre et focus pendant un recalcul ; ordre
  des intentions. Tests : `SelectAllTests`, tests de portée et de filtres,
  `GridHostedUpdateTests`.
- **Critères** : à 500 000, aucun blocage du fil principal > 50 ms dû à la
  projection ; résultat identique au calcul actuel (test d'équivalence).
- **Condition** : ne lancer que si G1 montre un blocage au-dessus de la cible à
  81 102, ou si une bibliothèque réelle de plusieurs centaines de milliers est
  visée (question produit, §9).

### G9 — Capacité et format du cache disque

- **Problème / bénéfice** : H11. Le plafond de 1 Gio est sous la taille des
  bibliothèques réelles.
- **Nature** : décision produit d'abord (espace disque accepté), puis mesure.
- **Approche possible** : budget relatif à la bibliothèque ou réglable ; taille
  de vignette adaptée à la cellule affichée (environ 420 px à 208 pt Retina
  au lieu de 512) ; qualité JPEG ou HEIF à comparer.
- **Critères** : taux de succès disque sur un parcours complet de « Librairie »,
  mesuré avant/après ; espace utilisé conforme à la décision.

### G10 — Mémoire en longue session

- **Problème / bénéfice** : objectif « mémoire maîtrisée » ; aucune mesure
  existante.
- **Approche** : mesure 30 minutes (G1) ; si une croissance apparaît, traiter
  sa cause ; réaction à la pression mémoire (`discardDecodedImages` existe
  déjà, n'est jamais appelé par l'application).
- **Critères** : objectif mémoire du §6.4.

### Dépendances

```
G1 ──► G2
G1 ──► (mesure avant de) G3, G4, G5, G6, G7, G8, G9, G10
G4 ──► G5 (la priorité n'aide que si la file n'est plus sérialisée par l'index)
G3, G6 ─ indépendantes
G7 ──► G8 (moins de recalculs avant de les déplacer)
```

---

## 9. Questions ouvertes

**À trancher par la mesure (G1)** :

1. Le symptôme « Contenu » apparaît-il analyse au repos, ou seulement quand
   elle tourne ? Au premier passage seulement, ou aussi aux suivants ? Sur un
   résultat net, ou surtout sur un résultat faible atténué ?
2. Quelle vue relance aujourd'hui la mesure de la fenêtre par rangée ?
3. Part réelle des succès mémoire, disque et original pendant un parcours
   « Contenu » de « Librairie ».
4. Empreinte mémoire du processus à 81 102 et à 500 000 photos, et sa dérive
   sur 30 minutes.

**À trancher par l'auteur** :

5. Bibliothèques visées : une bibliothèque réelle de 500 000 photos existe-t-elle
   ou est-elle prévue ? Sinon, G8 reste conditionnelle et 500 000 sert de
   garde-fou synthétique.
6. Espace disque accepté pour le cache de vignettes (G9).
7. « Changer la taille des vignettes » : le code n'offre aujourd'hui aucun
   réglage (`GridMetrics.targetWidth` = 190 pt fixe). Une taille réglable est
   une fonction nouvelle, hors de ce chantier ; G6 en préparerait le coût.
8. Fréquence de rafraîchissement de l'écran de référence (120 Hz ProMotion ou
   60 Hz), qui fixe la période des cibles.

---

## 10. Recommandation

Commencer par **G1**, puis **G2**.

- Le défaut le plus visible (défilement « Contenu ») a déjà été « corrigé » une
  fois sans banc conservé ; le corriger de nouveau sans mesure risquerait le
  même retour. G1 donne la cause, et une référence pour toutes les autres
  slices, comme l'exige le principe VIII.
- G1 ne change aucun comportement : risque minimal, et il départage en une
  passe les quatre hypothèses du §4.3.
- Dès que G1 a livré ses mesures avant, **G3** est la plus sûre des slices
  restantes (gain démontré, quelques lignes, tests existants) et peut être
  menée en parallèle de G2. **G4** vient ensuite : c'est le plus grand gain
  attendu sur le délai d'apparition des vignettes, dans le cas le plus
  fréquent sur une grande bibliothèque (cache froid).

---

## 11. Résultats de G1 (slice 099) et ordre actualisé

Ajouté le 2026-12-20 après les mesures M0 de la slice
[099](../specs/099-banc-fluidite-galerie/spec.md). Détail, conditions et
variabilité : [measures.md](../specs/099-banc-fluidite-galerie/measures.md).
Banc : `Scripts/gallery-bench.sh`. Ces résultats remplacent les hypothèses du
§4.3 là où ils les tranchent ; le reste du document n'est pas réécrit.

### 11.1 Ce que G1 a établi

| Sujet | Résultat (banc synthétique, fenêtre affichée, 120 Hz) | Hypothèse du §4.3 ou hotspot |
|---|---|---|
| « Contenu » au repos | Aussi fluide que « Nom » à 10 000, 100 000 et 500 000 : intervalles du pilote p95 8,3 ms, 0 au-delà de 32 ms | n° 1 (régression 057) non reproduite dans le banc |
| « Contenu » pendant l'analyse | Dégradé dès 10 000 : 57 à 86 intervalles du pilote au-delà de deux périodes par passage, p95 14 à 17 ms ; « Nom » 12 à 39 et 8,3 ms jusqu'à 100 000 | n° 2 confirmée, H3 et H12 |
| Mécanisme | Chaque publication d'avancement réévalue la fenêtre, applique la grille et remesure le relais de la barre d'outils ; en « Contenu », ligne d'état recomposée, en-tête, puces et passe de taille minimale de la fenêtre en plus | H1, H2, H3, H12 |
| Texte d'état qui change de largeur | Écarté pour le cas mesuré (texte fixe, avancement figé : même dégradation) | partie de n° 2 |
| « Nom » à 500 000 pendant l'analyse | Aussi dégradé que « Contenu » : `coupleIdentities` calculé sur toute la liste à chaque réévaluation | H12 |
| Grille réchauffée à 500 000 | Fluide (1 à 2 intervalles du pilote au-delà de deux périodes) | H6, H7, H8 sans effet visible au défilement réchauffé |
| Vignettes à froid (JPEG synthétiques, index de moins de 500 entrées) | 8 % des cellules ont leur image à l'apparition, délai p95 52 ms ; décodage 32 ms par original ; index réécrit 2,3 fois par vignette ; file de décodage non saturée à 1 600 pt/s, sauf une fois sur 15 (attente cumulée 10 s, cause non établie) | n° 3, H4, H10 |
| Disque chaud, mémoire froide | 29 % à l'apparition, délai p95 18 ms | H13 (pas de préchargement) |
| Mémoire | Plateau sur la série prolongée ; 1,1 Gio à 500 000 après « Contenu », dont environ 370 Mio non attribués | G10 |
| `L10n.localeBundle` | `Bundle(path:)` à chaque appel : 3 à 4 % du fil principal pendant l'analyse | nouveau (H15) |
| Recalcul de la liste à 500 000 | 324 ms échantillonnés dans `recomputeDisplayedPhotos` à la sortie de « Contenu » (un seul profil, à confirmer par mesure) | H9 |

Les intervalles cités sont ceux des rappels du `CADisplayLink` qui pilote le
défilement, pas les images présentées à l'écran (définitions :
[measures.md](../specs/099-banc-fluidite-galerie/measures.md), §2.0). G1
démontre une cause **dans le banc** ; ce n'est pas encore une explication
exhaustive du symptôme réel : analyse simulée sans encodeur, pas de mesure
sur la bibliothèque réelle, mémoire observée quelques minutes seulement
(§5 de measures.md).

Non tranché : effet de la charge CPU réelle de l'analyse, trackpad, écran à
60 Hz, résultat faible atténué (hypothèse n° 4), « Librairie » réelle. Le
relevé de l'auteur ([quickstart](../specs/099-banc-fluidite-galerie/quickstart.md))
les couvre en partie.

### 11.2 Ordre actualisé

1. **G7 restreinte, puis G2** : la cause mesurée du symptôme est la cadence
   des publications d'analyse multipliée par le coût de chaque réévaluation.
   - **G7a — Avancement de l'analyse publié à cadence bornée** (quelques
     hertz, état final garanti, un seul statut par photo) : traite les deux
     modes à la fois, à toutes les tailles, sans toucher aux vues. Critère :
     `content-analysis` et `name-analysis` au niveau de `*-warm` sur le banc.
     *Close comme slice
     [100](../specs/100-cadence-avancement-analyse/spec.md) : 0,5 s ;
     intervalles longs du pilote pendant l'analyse ÷ 2 à 6, encore 2 à 3 fois
     le repos ; sans défilement, retards de reprise de 17 à 21 ms plus
     fréquents (une par mise à jour) ; pas d'essai manuel avec une vraie
     analyse ([mesures](../specs/100-cadence-avancement-analyse/measures.md)).*
   - **G2 — Coût d'une réévaluation en « Contenu »** : modèle de ligne d'état
     calculé une fois par changement, libellé accessible de l'en-tête idem,
     relais de la barre d'outils mesuré seulement quand sa géométrie change
     (H2), cache du bundle de `L10n` (H15). Utile même avec G7a, car toute
     autre publication (décision, note, sélection) paie ce coût.
     *Slice
     [101](../specs/101-cout-reevaluation-contenu/spec.md), close le 2026-12-21 : seul le cache
     du bundle de `L10n` est retenu (intervalles longs du pilote ÷ 2,4 sous
     publications rapprochées, gain dans le bruit à 0,5 s, aucune
     régression). Modèle de ligne d'état gardé : sans gain, retiré. Relais de
     la barre : mesure relancée par le titre réaffecté à chaque réévaluation ;
     la garde sur sa valeur dégrade les retards de reprise, retirée et
     renvoyée à G7b, avec le coût résiduel de 17 à 25 ms par mise à jour
     ([mesures](../specs/101-cout-reevaluation-contenu/measures.md), §4).*
   - **G7b — `coupleIdentities` et grille isolée des publications sans
     rapport** (H12) : nécessaire pour « Nom » à 500 000.
2. **G4 — Index du cache réécrit par vignette** : confirmé en nombre (2,3
   réécritures par vignette), coût croissant avec l'index ; peut aussi
   expliquer la saturation ponctuelle de la file. Les bons résultats à froid
   de G1 portent sur un index neuf : la mesure avant de G4 se fera avec le
   cache temporaire du banc pré-rempli près du plafond réel (environ 18 500
   entrées), sans toucher au cache habituel (measures.md, §6).
3. **G3** (mises à jour ciblées) et **G6** (disposition sans requête par
   élément) : gains micro démontrés mais sans effet visible au défilement
   réchauffé ; à mener quand une mesure (clic, filtre, publication) les
   désigne.
4. **G5** (priorité au visible) : la file ne sature pas à 1 600 pt/s ; à
   reconsidérer après G4 et avec un défilement plus rapide.
5. **G8** : toujours conditionnelle ; le recalcul de 324 ms à 500 000 est un
   premier indice, à mesurer par le banc.
6. **G9** : décision produit inchangée. **G10** : plateau mesuré sur
   quelques minutes ; mesure de 30 minutes et attribution des 370 Mio de
   « Contenu » à faire.

Les critères chiffrés du §6.4 restent provisoires : le banc fournit
maintenant les valeurs de départ (§11.1), pas encore celles de « Librairie ».
