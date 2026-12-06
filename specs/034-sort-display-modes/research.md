# Research : Tri et modes d'affichage

Date : 2026-12-06. Décisions d'implémentation. La spécification reste la référence d'usage.

## 1. Clé de classement

**Decision** : le sens croissant est la séquence déjà produite par le catalogue. Le sens décroissant est l'inverse exact de cette séquence. Le chemin chaud n'appelle pas un second comparateur.

La requête actuelle, `Catalog.fetchPhotos` :

```sql
SELECT * FROM src_asset WHERE root_id = ? ORDER BY rel_path COLLATE NOCASE, rel_path
```

`COLLATE NOCASE` de SQLite ne replie que les vingt-six lettres ASCII `A`–`Z` vers `a`–`z`. Les lettres accentuées ne changent pas. La seconde clé, `rel_path` sans collation, compare les octets UTF-8. Pour un UTF-8 bien formé, cet ordre est celui des codes Unicode. `(root_id, rel_path)` est unique : la paire ordonne totalement. L'inverse de la séquence croissante est donc exactement `ORDER BY rel_path COLLATE NOCASE DESC, rel_path DESC`.

`recomputeDisplayedPhotos` filtre le tableau `photos`, déjà dans cet ordre. Le filtre, la période (`PeriodIndex.photos(in:of:)`) et les collections conservent l'ordre du tableau. On inverse `displayedPhotos` seulement quand le sens est décroissant.

Une fonction pure `LibraryPathOrder.comesBefore` documente la même comparaison, pour les tests. Elle est vérifiée contre `fetchPhotos` sur un catalogue temporaire (casse ASCII, accent, deux dossiers, même nom de fichier). Si elle diverge du SQL, le test échoue. L'application ne l'utilise pas pour réordonner une bibliothèque : un écart Swift / SQLite ne doit pas changer l'ordre réel.

Exemples qui verrouillent la règle :

| Croissant | Pourquoi |
|---|---|
| `A.jpg` puis `a.jpg` | égaux après repli ASCII ; `A` (U+0041) précède `a` (U+0061) |
| `e.jpg` puis `é.jpg` | `é` n'est pas replié ; `e` (U+0065) précède `é` (U+00E9) |
| `2020/b.jpg` puis `2021/a.jpg` | le chemin entier, pas le nom affiché |
| `a/b.jpg` puis `B/a.jpg` | après repli, `a/...` précède `b/...` |

Le nom affiché dans la liste est `Photo.fileName`. Il n'est pas la clé.

**Rationale** : la slice demande de réutiliser la clé actuelle et d'inverser l'ordre, pas d'en inventer une autre. Inverser le tableau déjà trié est O(n), sans entrée-sortie, et ne peut pas diverger du croissant.

**Alternatives considered** : réécrire la requête avec `DESC` (même résultat, mais un second chemin de lecture) ; trier en Swift avec `localizedStandardCompare` (ordre différent de celui d'aujourd'hui, notamment pour les accents et la locale) ; trier par nom de fichier, date ou note (hors périmètre).

Relecture T001, 2026-12-06 : `Catalog.fetchPhotos` utilise encore `ORDER BY rel_path COLLATE NOCASE, rel_path`. `recomputeDisplayedPhotos` filtre cette liste sans la réordonner. `testThereIsNoSortOrDisplayControlAnywhere` interdit encore les libellés. Aucun écart avec ce document.

## 2. Où l'ordre est appliqué

**Decision** : un seul endroit, à la fin de `AppModel.recomputeDisplayedPhotos`, après le périmètre et `filters`. `photos` reste l'ordre croissant du catalogue. Tout ce qui lit `displayedPhotos` suit le sens : flèches, plage, ⌘A, actions groupées (`SelectionRules.target`), vue agrandie, comparaison, glisser-déposer.

Ce recalcul n'arme pas `pendingViewChange`. Ce drapeau réduit la sélection à la photo principale lors d'un changement de vue. Un changement de sens ou de mode garde les identifiants, par la voie `SelectionRules.afterRefresh` déjà appelée quand le drapeau est faux.

**Rationale** : la sélection, la navigation et le glisser-déposer lisent déjà `displayedPhotos`. Les y brancher un par un laisserait un parcours dans l'ancien ordre.

**Alternatives considered** : inverser seulement les index de la collection (la vue agrandie continuerait l'ordre croissant) ; traiter le changement comme un changement de vue (la sélection multiple serait réduite à une photo, ce que FR-012 interdit).

## 3. Préférences

**Decision** : deux clés dans le `UserDefaults` déjà injecté dans `AppModel`, sur le modèle de `advanceAfterDecision` et `automaticTechnicalReading`.

| Clé | Valeurs | Absente ou illisible |
|---|---|---|
| `librarySortDirection` | `ascending`, `descending` | `ascending` |
| `libraryDisplayMode` | `thumbnails`, `list` | `thumbnails` |

Lecture à l'initialisation. Écriture seulement dans les méthodes qui appliquent un choix de la personne. Portée : l'application, toutes les bibliothèques. Pas une colonne, pas une table. Les tests passent une suite temporaire, comme les suites de sélection déjà écrites. Changer de bibliothèque ne retire pas les clés.

**Rationale** : ce sont des préférences d'interface, pas des données de tri. Le commentaire de `displayedLibraryPreferenceKey` sépare déjà ce genre de clé du catalogue. Une valeur par bibliothèque serait une convention nouvelle, sans demande.

**Alternatives considered** : une ligne dans le catalogue (mélange une préférence d'écran avec les photos) ; une valeur par bibliothèque (autre portée que les préférences d'interface existantes) ; `@AppStorage` lu depuis la vue (les tests du modèle ne pourraient plus injecter la suite).

## 4. Boutons et menus

**Decision** : dans `FilterSearchRow`, l'ordre visuel est la recherche (extensible), `FiltersButton`, **Trier**, **Affichage**. Mêmes métriques que `FiltersButton` : police 12,5 medium, padding horizontal 12 et vertical 6, rayon 8, bordure 1. Fond `Theme.card` et bordure `Theme.separator` au repos. Menu ouvert : texte `Theme.peach`, bordure `Theme.copper`, fond `Theme.copper` à 0,18. `Theme.swift` n'est pas modifié.

Le menu est un petit volet ancré au bouton, sur le fond `Theme.card`, avec le même langage que `FilterOptionRow` (coche cuivre, survol `Theme.selectedRow`, trait d'accessibilité sélectionné). Ce n'est pas un menu système : le menu système ne prend pas le fond chaud. Les lignes de ce volet sont parcourables au clavier. Celles du panneau de filtres restent `focusable(false)`.

Marqueurs de disposition : `sort-button`, `display-button`, et, menu ouvert, `sort-option` / `display-option` avec le libellé de l'entrée. Pas de `density-button` : la densité des vignettes reste `GridMetrics`.

Icônes SF Symbols, masquées à l'accessibilité, même échelle que `slider.horizontal.3` : **Trier** garde `arrow.up.arrow.down`. **Affichage** utilise `square.grid.2x2` en vignettes et `list.bullet` en liste. Le nom accessible reste le libellé du bouton. La valeur accessible énonce le choix.

Ouvrir **Trier**, **Affichage** ou le panneau **Filtres** ferme les deux autres. Fermer le panneau de filtres par cette voie abandonne le brouillon, comme un clic à l'extérieur (slice 026). Fermer un menu de présentation ne change pas le choix.

Échap ferme le menu sans changement et rend le clavier à la grille (`requestGridFocus`). Après un vrai changement, le clavier revient aussi à la grille.

**Rationale** : la maquette `filtragecompact.png` aligne les trois boutons à droite de la recherche. Le panneau de filtres a déjà le langage visuel et les traits d'accessibilité à réemployer.

**Alternatives considered** : `SwiftUI.Menu` / `NSMenu` (clavier gratuit, fond système hors palette) ; laisser le panneau de filtres ouvert en même temps (deux volets superposés).

## 5. Liste dans la collection existante

**Decision** : `PhotoGridView` reste la seule liste de photos. En mode liste, la disposition est un flux à une colonne, hauteur de ligne fixe assez basse pour rester compacte (vignette d'environ 32 pt, ligne d'environ 44 pt). Un `PhotoListItem` distinct de `PhotoItem` dessine la ligne, pour ne pas réécrire la cellule de grille. Le même data source, les mêmes délégués de sélection et `pasteboardWriterForItemAt` servent les deux modes.

La ligne montre `Photo.fileName` (tronqué en queue), la bande d'étoiles déjà utilisée (`NoteBand`) et l'indicateur de décision déjà utilisé. L'info-bulle reste le chemin relatif. Les étoiles cliquables de la vignette le restent sur la ligne. La décision affichée n'est pas un nouveau bouton.

`GridMetrics.columns(forWidth:)` ne change pas : les vignettes gardent leur densité. En liste, `moveSelection` passe `columns: 1` à `GridMetrics.target`. Haut et gauche reculent d'une photo, bas et droite avancent d'une, dans `displayedPhotos`.

Le changement de mode recharge la disposition et les cellules visibles. Il ne reconstruit pas `photos`.

**Rationale** : la constitution place la grille, le zoom et le clavier dans AppKit. Reprendre `NSCollectionView` conserve la virtualisation, ⌘A, la plage, le glisser-déposer de la slice 027 et `cancelLoading` dans `didEndDisplaying`. Une `List` SwiftUI ou un `NSTableView` recopieraient ces gestes.

**Alternatives considered** : `NSTableView` avec colonnes (ouvre le tri par en-tête, hors périmètre) ; une liste SwiftUI (second parcours clavier) ; réutiliser `PhotoItem` tel quel (la cellule carrée n'est pas une ligne, et la modifier risque la grille).

## 6. Vignettes, cache, annulation

**Decision** : `PhotoListItem` construit le même `ThumbnailRequest` que `PhotoItem` (bibliothèque, chemin, taille, date, URL). Le chargeur garde son `maxPixel` de 512. La clé de cache est donc la même : passer en liste réutilise les vignettes déjà décodées. Aucune demande d'image entière. `startLoading` ne part que pour une cellule affichée. `didEndDisplaying` appelle `cancelLoading`, comme aujourd'hui. `ThumbnailCacheBudget.initial` n'est pas modifié (256 Mio, 8 Mio par entrée, 1 Gio, 2 Mio par fichier, 16 Mio de dépassement).

Un test de liste compte les demandes : leur nombre reste borné par les cellules devenues visibles, pas par la taille du résultat. Le test des 20 000 chemins ne décode aucune image.

**Rationale** : FR-015 et SC-004. Une seconde taille de vignette doublerait le cache au moment du basculement.

**Alternatives considered** : une vignette plus petite avec un autre `maxPixel` (nouveau décodage de toute la fenêtre) ; précharger tout le résultat (interdit).

## 7. Garder la photo principale visible

**Decision** : `PhotoGridView.reflect` ne défile que si l'identifiant principal a changé (`primaryChanged`). Un changement de sens ou de mode garde cet identifiant et déplace son index. Il faut donc une demande explicite, distincte de ce garde-fou.

`AppModel` publie un jeton incrémenté seulement lors d'un vrai changement de sens ou de mode. La grille, une fois la nouvelle disposition posée, appelle le `scrollIntoView` existant sur l'index courant de la photo principale. `scrollToVisible` ne déplace pas une cellule déjà entièrement visible. S'il n'y a pas de photo principale, le jeton ne choisit personne et ne ramène pas l'écran sur une autre photo. Le retour de la vue agrandie garde son `pendingReveal` actuel.

**Rationale** : réutiliser le défilement « principale changée » laisserait la photo hors écran après une inversion, ou forcerait un défilement à chaque arrivée de photos. Le garde-fou de la slice 012 reste en place pour la découverte.

**Alternatives considered** : toujours révéler à chaque `reflect` (la découverte ferait défiler) ; mémoriser le décalage en points (illisible quand la hauteur de cellule change).

## 8. Ce que la slice 026 interdit encore dans le code

**Decision** : `FilterBarLayoutTests.testThereIsNoSortOrDisplayControlAnywhere` et le balayage des sources qui refuse les chaînes `"Trier"` et `"Affichage"` sont remplacés. Le nouveau test affirme la présence des deux boutons dans `library-header`, leur absence hors de l'en-tête (la vue agrandie et la comparaison cachent déjà l'en-tête), et l'absence persistante de `density-button`. La vérification de la slice dira pourquoi l'assertion change.

`LibraryWindow.header` porte encore le commentaire « Ni Trier ni Affichage ». Il est mis à jour dans la même tâche que les boutons. `FilterCriteria.swift`, les scripts et `Theme.swift` ne sont pas au diff.

**Rationale** : la constitution VI n'autorise un changement d'assertion que si la règle a changé, et exige de le consigner. Ici, la règle change par cette slice.

**Alternatives considered** : laisser le test et contourner les libellés (le test échouerait, ou les boutons n'auraient pas leur nom).

## 9. Fenêtre étroite et accessibilité

**Decision** : `FlowLayout` existe déjà (espacement 8). À 1 020 × 640, la recherche, **Filtres**, **Trier** et **Affichage** peuvent passer à la ligne ; aucun ne sort de la fenêtre. La taille minimale de la fenêtre reste celle d'aujourd'hui. En liste, la priorité de compression va au nom ; la vignette, les étoiles et la décision gardent une largeur minimale. Pas de défilement horizontal de la ligne.

Le bouton est `.focusable()`, comme **Filtres**. Le volet ouvert prend les flèches, Retour et Échap. VoiceOver : nom du bouton, valeur du choix, entrées avec le trait sélectionné, ligne combinant nom, étoiles et décision. La coche et les symboles de décision portent l'information ; la couleur la renforce.

**Rationale** : FR-016 et FR-017. Le flux de la slice 026 sait déjà passer à la ligne.

**Alternatives considered** : réduire la police des boutons (ils ne seraient plus de la même taille que **Filtres**) ; une barre qui défile horizontalement (les commandes sortent de la fenêtre).
