# Vérification — Tri et modes d'affichage (slice 034)

Date : 2026-12-06. État : **close, avec réserves**. Aucun commit, aucun push, aucune installation dans `/Applications`. `Scripts/run-app.sh`, `Scripts/install-app.sh`, `Sources/MediaHubCulling/Theme.swift` et `Sources/CullingCore/FilterCriteria.swift` n'ont pas de diff.

Réserves de clôture, non levées :

- Le parcours réel de `quickstart.md` n'a pas été exécuté.
- VoiceOver n'a pas été exécuté.
- Les captures hors écran ne valident pas le rendu de la barre latérale.

Deux choses ne doivent pas être confondues :

- Les cases de `checklists/tri-affichage.md` et de `checklists/requirements.md` sont une **relecture des exigences** (le texte est assez précis pour coder). Une case cochée ne dit pas qu'un essai a été exécuté.
- Les essais réellement exécutés sont ceux des sections 1 et 2. La section 3 liste ce qui reste à faire.

## 1. Compilation et tests automatisés

| Commande | Résultat |
| --- | --- |
| `swift build` (racine, `Package.swift`) | `Build complete` |
| `swift test` (une passe complète, après les tests ciblés) | **0 échec**. `MediaHubCullingTests` 722 exécutés (9 ignorés), `CullingMediaTests` 569 (46 ignorés), `CullingCoreTests` 381. Les ignorés sont les mesures et les captures déjà conditionnelles, pas des tests de cette slice |

Tests ciblés relancés avant la passe complète, tous verts : `LibraryOrderTests`, `LibraryPresentationModelTests`, `LibraryPresentationGridTests`, `LibraryListTests`, `FilterBarLayoutTests`.

| Fichier | Ce que l'essai a montré |
| --- | --- |
| `LibraryOrderTests` | Les paires documentées (`A`/`a`, `e`/`é`, dossiers, chemins complets) suivent la comparaison pure. L'ordre SQL de `fetchPhotos` sur un catalogue temporaire coïncide avec elle. Le décroissant de ces chemins est leur inverse. Une valeur absente ou inconnue se lit croissant / vignettes et n'est pas réécrite. 20 000 chemins s'inversent sans image |
| `LibraryPresentationModelTests` | Le décroissant inverse tout le résultat et garde les identifiants sélectionnés, y compris la photo principale. La cible d'une action groupée suit le nouvel ordre. Recherche (`c.jpg`) et filtre (PNG, résultat vide) s'inversent avec le résultat. Collection manuelle, période, collection intelligente : même inverse. Personne inconnue : résultat vide, puis le retour à la bibliothèque reste décroissant. La préférence survit à un autre modèle et à un changement de bibliothèque. Ouvrir Trier abandonne le brouillon de filtres sans rendre le focus au bouton Filtres ; ouvrir Filtres ferme le menu sans changer l'ordre. Vue Personne non vide : voir le rejeu ci-dessous |
| `LibraryPresentationGridTests` | Après inversion, la même photo principale, passée en fin de grille, est ramenée dans la zone visible. Si elle est déjà en tête, l'écran ne bouge pas. Une sélection vide le reste |
| `LibraryListTests` | La ligne reprend le même `ThumbnailRequest` que la vignette, tronque le nom en fin, énonce le nom, les étoiles et la décision. Une colonne : droite et bas avancent, haut recule. Plage, ⌘A, glissement de toute la sélection y compris hors écran, touche P et clic d'étoile. Les demandes lancées sont moins nombreuses que les photos. Annuler une demande en cours est compté. Les vignettes gardent plusieurs colonnes |
| `FilterBarLayoutTests` | Trier et Affichage sont dans l'en-tête, à droite de Filtres sur la fenêtre large, avec les valeurs accessibles Croissant et Vignettes. Le menu marque le choix courant. Le fermer ne change ni l'ordre ni le jeton de révélation. `density-button` reste absent, y compris dans les sources. Les autres absences (pastilles, badge, anciens boutons de critères, enregistrement, panneau fermé) restent exigées |

## 1 bis. Rejeu du 2026-12-06, vue Personne non vide

Commande : `swift test --filter LibraryPresentationModelTests`.

Résultat exact : `Test Suite 'LibraryPresentationModelTests' passed`. **Executed 7 tests, with 0 failures (0 unexpected) in 0.352 (0.353) seconds.** Le cas ajouté, `testAPersonViewWithPhotosReversesKeepsTheSelectionAndLimitsGroupedActions`, a passé en 0.047 seconde dans cette suite.

Le jeu est celui de `SelectionTestHost`. `writeKeywordRead` associe Camille à `2024/03/a.jpg`, `2024/03/c.jpg` et `vrac/h.jpg`. `2024/03/b.jpg` reste dans la bibliothèque et hors de la vue. Ordre croissant du résultat : `a.jpg`, `c.jpg`, `h.jpg`. Décroissant : `h.jpg`, `c.jpg`, `a.jpg`. Le passage liste puis vignettes garde les identifiants sélectionnés et la photo principale `h.jpg`. ⌘A (`selectAllDisplayed`) ne couvre que ces trois photos. `decide(.keep)` écrit `keep` pour ces trois chemins et aucune ligne pour `b.jpg`.

La passe complète antérieure (722, 569 et 381 tests) ne contient pas ce septième cas. Elle n'a pas été relancée.

## 2. Ce qui a été regardé

Captures hors écran (`bitmapImageRepForCachingDisplay`) de la fenêtre synthétique de `SelectionTestHost`, huit photos, aucun catalogue personnel, `Scripts/run-app.sh` non lancé. Fichiers dans `captures/` :

- `vignettes-1280.png` : recherche, Filtres, Trier et Affichage sur une seule ligne. Grille de vignettes, noms et étoiles.
- `liste-1280.png` : mêmes boutons. Lignes compactes, miniature plus petite qu'une vignette, nom à gauche, étoiles à droite. Les huit photos tiennent dans la fenêtre.
- `vignettes-1020.png` et `liste-1020.png` : à 1 020 pt de large, Affichage passe sous la recherche. Les boutons restent dans la fenêtre. Le titre est tronqué. La liste montre encore les huit lignes. Le pied des raccourcis se replie (les mots « Espace » et « sans décision » sont coupés sur deux lignes). Ce pied n'a pas été modifié.
- `menu-trier-1280.png` : Trier est ouvert (cuivre et pêche). Le volet, au-dessus de la grille, propose Croissant coché et Décroissant.

La colonne de gauche de ces bitmaps est blanche. Ces captures ne valident pas le rendu de la barre latérale.

## 3. Réserves non levées

- Le parcours réel de `quickstart.md`, avec `./Scripts/run-app.sh` et une bibliothèque personnelle : non exécuté.
- VoiceOver : non exécuté. Les libellés et les valeurs restent ceux des marqueurs et de la ligne de liste.
- Les captures hors écran ne valident pas le rendu de la barre latérale.
- Clavier et souris physiques : les flèches, ⌘A et la touche P sont des `NSEvent` envoyés à la grille d'essai. Le menu a été ouvert par le modèle, pas par un clic.
- Le plafond de chargement est prouvé sur 40 lignes synthétiques indisponibles, pas sur une photothèque.
- Le pied des raccourcis à 1 020 pt, vu replié sur la capture, n'a pas été comparé à une capture d'avant cette slice.
