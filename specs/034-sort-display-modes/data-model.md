# Data model : Tri et modes d'affichage

Aucune table. Aucune migration. Les photos, les décisions, les notes et les collections ne gagnent pas de champ.

## LibrarySortDirection

Sens du résultat affiché.

| Champ | Contrainte |
|---|---|
| `value` | Requis. Exactement `ascending` ou `descending`. |

Valeur stockée : la chaîne `ascending` ou `descending`, clé `librarySortDirection`. Toute autre valeur, un type inattendu, ou l'absence de clé, se lit `ascending`.

## LibraryDisplayMode

Présentation du même résultat.

| Champ | Contrainte |
|---|---|
| `value` | Requis. Exactement `thumbnails` ou `list`. |

Valeur stockée : la chaîne `thumbnails` ou `list`, clé `libraryDisplayMode`. Toute autre valeur, un type inattendu, ou l'absence de clé, se lit `thumbnails`.

## LibraryPresentationPreference

Les deux choix, lus et écrits ensemble dans le `UserDefaults` injecté à `AppModel`.

| Champ | Contrainte |
|---|---|
| `sortDirection` | Requis. `LibrarySortDirection.value`. Défaut lu : `ascending`. |
| `displayMode` | Requis. `LibraryDisplayMode.value`. Défaut lu : `thumbnails`. |
| `scope` | L'application entière. Toutes les bibliothèques. Ni le catalogue, ni une bibliothèque, ni une photo. L'écriture n'a lieu que sur un choix de la personne. |

Changer de bibliothèque, de collection, de personne ou de période ne modifie pas ces champs.

## LibraryPathOrder

Règle pure, pas une donnée enregistrée. Elle décrit l'ordre déjà produit par `ORDER BY rel_path COLLATE NOCASE, rel_path`. Le chemin chaud n'en a pas besoin pour réordonner : il inverse le tableau.

| Règle | Contrainte |
|---|---|
| Clé | Le chemin relatif déjà stocké, tel quel. Pas de nouvelle normalisation. Pas le nom de fichier affiché. |
| Premier temps | Repli des seules lettres ASCII `A`–`Z` vers `a`–`z`. |
| Second temps | Si le premier temps est égal, comparaison des caractères d'origine, du plus petit code au plus grand. |
| Unicité | Un chemin relatif est unique dans une bibliothèque. |
| `descending` | Inverse exact de la séquence `ascending`. Pas une autre clé. |

## DisplayedResult

Le tableau `displayedPhotos` après `recomputeDisplayedPhotos`.

| Champ | Contrainte |
|---|---|
| `photos` | Les photos du périmètre courant (bibliothèque, collection manuelle, collection intelligente, personne, période), puis la recherche, puis les filtres. L'identité et le nombre ne dépendent pas du sens ni du mode. |
| `order` | L'ordre croissant du catalogue, ou son inverse exact si `sortDirection` est `descending`. Tout le résultat, pas les seules cellules visibles. |

`photos` (le tableau source du catalogue) reste croissant. Seul `displayedPhotos` porte le sens.

## ListRow

Présentation, pas une entité enregistrée. Une ligne par photo de `DisplayedResult.photos`, en mode `list`.

| Champ | Contrainte |
|---|---|
| `thumbnail` | La même demande que la cellule de grille (`ThumbnailRequest` identique, `maxPixel` 512). Demandée seulement quand la ligne s'affiche. Annulable quand elle disparaît. |
| `fileName` | `Photo.fileName`, une ligne, tronqué en queue. Ce n'est pas la clé de tri. |
| `stars` | La bande déjà calculée pour la grille, y compris « Sans note » et « À vérifier ». |
| `decision` | L'indicateur déjà utilisé (coche, horloge, croix, ou rien). Pas un nouveau contrôle. |

Pas de colonne supplémentaire. Le chemin relatif peut rester l'info-bulle.

## Selection conservée

Pas un nouveau modèle. `SelectionState` reste celui de la slice 011.

| Règle | Contrainte |
|---|---|
| Changement de sens ou de mode | Les identifiants sélectionnés restent, hors écran compris. `pendingViewChange` n'est pas armé. La voie est `afterRefresh`, pas `afterViewChange`. |
| Photo principale | `SelectionState.primary`, inchangée. Ramenée à l'écran si elle est dans le résultat et pas déjà entièrement visible. |
| Plage, ⌘A, flèches, actions groupées | Lisent `DisplayedResult.order`. |

## Transitions

```text
préférence absente ──lecture──► ascending + thumbnails
choix Croissant / Décroissant ──écriture──► sortDirection
choix Vignettes / Liste ──écriture──► displayMode
valeur illisible ──lecture──► le défaut du champ, sans écrire à la place de la personne
changement de sens ou de mode ──► même SelectionState, nouvel ordre ou nouvelle disposition
```

Aucune de ces transitions n'écrit dans un dossier de photos ni dans le catalogue.
