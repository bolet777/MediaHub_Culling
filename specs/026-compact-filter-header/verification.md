# Vérification — En-tête compact et panneau « Filtrer les photos » (slice 026)

Date : 2026-12-05. État : **implémentée, non validée à la main par la personne qui l'utilisera**. Aucun commit, aucune installation dans `/Applications`. `Sources/CullingCore/FilterCriteria.swift`, `Scripts/run-app.sh` et `Scripts/install-app.sh` ne sont pas modifiés (`git diff` vide sur ces trois fichiers, ainsi que sur `PhotoGrid.swift` et `Theme.swift`).

Trois sortes de preuves sont séparées ci-dessous : ce que les **tests automatisés** ont donné, ce que l'**agent a regardé** (captures de la vraie fenêtre, sur fixtures synthétiques), et ce qui **n'a pas été fait**.

## 1. Compilation et tests

| Commande | Résultat |
| --- | --- |
| `swift build` | `Build complete`, sans avertissement dans les fichiers de la slice |
| `swift test` (une passe complète) | 1 561 tests exécutés (`MediaHubCullingTests` 665, `CullingMediaTests` 526, `CullingCoreTests` 370), 53 ignorés (mesures et captures sur demande), **1 échec** |

**L'échec n'est pas de la slice** : `IndexingResponsivenessTests.testAFailingDecisionDuringIndexingKeepsTheNonModalMessageAndTheReadingGoesOn` (`database is locked` dans `TestCatalog.rawExecute`). Reproduit à l'identique, seul et trois fois de suite, sur le dépôt **à `HEAD` sans aucune de mes modifications** (copie extraite par `git archive`, ses 4 tests dont celui-là : 1 échec, même message). Cause non analysée : c'est un verrou SQLite entre le test et sa propre connexion, dans cet environnement.

Tests ajoutés par la slice : **40** (+ 1 capture sur demande).

| Fichier | Tests | Ce qu'ils couvrent |
| --- | --- | --- |
| `FilterPanelSessionTests` (nouveau) | 23 | brouillon, session absente / ouverte / tenue, appliquer, abandonner, dialogue à trois issues, feuille annulée, succès qui termine la session |
| `FilterBarModelTests` | +9 | recherche sans brouillon ; brouillon sans effet avant « Appliquer » ; abandon et réouverture ; pastille / « Tout effacer » / recherche qui terminent la session ; mot-clé résolu à « Appliquer » **et échec réel** (table renommée) sans écriture partielle ; une seule surface à la fois, `canSaveCollection` lu sur les critères appliqués ; échec de mot-clé pendant « Appliquer puis enregistrer » sans feuille ; changement de bibliothèque qui ferme dialogue et session ; libellés lisibles sans la couleur ; régression « même texte réécrit » (voir §4) |
| `FilterBarLayoutTests` | +3 (et 2 réécrits) | en-tête fermé sur deux lignes ; grille au même cadre panneau ouvert / fermé à 1 020 × 640 et 1 280 × 800 ; panneau qui défile et reste dans la fenêtre ; 12 pastilles + titre long ; absence de « Trier » et « Affichage » (marqueurs, libellés, balayage des sources) |
| `FilterPanelInteractionTests` (nouveau) | 5 | événements réels envoyés à une vraie `NSWindow` : clic sur « Filtres » (ouvre, abandonne), clic sur le voile de la grille, de la barre latérale et de l'aperçu, clic sur une pastille panneau ouvert (un seul clic), Échap, Entrée, parcours section → choix → « Appliquer » → clavier rendu à la grille, « Fermer » → la grille ne vole pas le focus, dialogue = vraie feuille à trois boutons et Échap = « Annuler » |

## 2. Assertions existantes réécrites (règle changée, pas affaiblies sans raison)

Principe VI de la Constitution : aucune assertion n'a été supprimée pour faire passer un test. Chaque modification ci-dessous remplace une mesure qui décrivait l'ancienne interface par la mesure équivalente pour la nouvelle règle.

| Test | Avant | Après | Raison |
| --- | --- | --- | --- |
| `FilterBarLayoutTests.testTheClosedHeaderIs…` (ex-024) | la barre fermée contenait Décisions, Étoiles, Mots-clés, Plus de filtres | elle ne contient que recherche et « Filtres » ; la grille commence à 78 pt du haut (mesuré) contre 142,5 pt avant, soit 64,5 pt gagnés ; le test exige au moins 50 pt | l'en-tête est compact (FR-001, SC-001) |
| `FilterBarLayoutTests.testTheFullBarStays…` (ex-024) | barre pleine avec ses menus | pastilles (8), badge `8 filtres appliqués`, « Tout effacer » dans la fenêtre | idem |
| `KeywordLayoutTests.testOpeningTheKeywordList…` | `XCTAssertLessThan(open.grid.height, reference.grid.height)` : la liste raccourcit la grille ; `openKeywordList` / `closeKeywordList` | `XCTAssertEqual(open.grid, reference.grid)` : le panneau est posé sur la grille ; `openFilterPanel` + `loadKeywordList` / `abandonFilterDraft` | la liste est une section du panneau, pas un bloc au-dessus de la grille |
| `ViewerLayoutTests.testOpeningTheViewerRemovesTheLibraryHeader…` | `keyword-list-button` dans l'en-tête (3 endroits) ; `gained > 0` ; liste ouverte masquée avec l'en-tête | `filters-button` ; `gained > -20` ; session du panneau tenue pendant la vue agrandie puis panneau de retour avec le même brouillon, `fittingSize` ≤ 640 pt | l'en-tête compact est plus court que la barre de la photo : l'image ne gagne plus de place sur la grille. L'égalité exacte « gain = en-tête retiré − barre de la photo » est **conservée** |
| `StarLayoutTests` | bouton `star-filter-button` (libellé « Étoiles », valeur « actif ») | pas de bouton ; pastille « Au moins 5 étoiles », badge `1 filtre appliqué`, section `filter-section-stars` « actif » dans le panneau | le critère se choisit dans le panneau |

## 3. Ce que l'agent a regardé

Captures de la **vraie fenêtre** (`screencapture -l`), sur la bibliothèque **synthétique** de `SelectionTestHost` (8 photos, créée dans un dossier temporaire). Aucune bibliothèque réelle n'a été ouverte, `Scripts/run-app.sh` n'a pas été lancé. Dans `specs/026-compact-filter-header/` : [avant-en-tete.png](avant-en-tete.png) (avant la slice, `HEAD`) et [apres-en-tete.png](apres-en-tete.png), même fenêtre, même fixture. Dans `captures/` :

- `apres-sans-filtre-1020.png` : deux lignes, ni pastille, ni badge, ni Trier, ni Affichage. La grille commence à 78 pt du haut de la fenêtre (mesure du test) contre 142,5 pt avant.
- `apres-filtres-appliques-1020.png` et `…-large.png` : pastilles, badge 3 = 3 pastilles, « 8 photos sur 8 ».
- `apres-panneau-ouvert-1020.png` et `…-large.png` : panneau sous l'en-tête, voile sur grille, barre latérale et aperçu, en-tête non voilé, grille inchangée.
- `apres-panneau-mots-cles-1020.png` : section « Mots-clés » déployée dans le panneau, qui défile ; « Appliquer » et « Fermer » restent visibles.
- `apres-nombreuses-pastilles-1020.png` et `…-panneau-1020.png` : 12 pastilles qui passent à la ligne, titre tronqué, « Tout effacer » visible, rien ne sort ; panneau ouvert sous les pastilles.
- `apres-panneau-ferme-apres-abandon-1020.png` : retour à l'état d'avant l'ouverture.
- `apres-panneau-tenu-derriere-dialogue-1020.png` : panneau tenu pendant le dialogue.

Checklist de `quickstart.md` (essai visuel) :

| # | Vérification | Par quoi |
| --- | --- | --- |
| 1 | deux lignes sans filtre | capture + test |
| 2 | plusieurs filtres, badge = pastilles | capture + test |
| 3 | panneau ouvert : grille immobile, brouillon sans effet, abandon par Fermer / Échap / voile / second clic | captures + tests d'événements |
| 4 | « Appliquer » : photos, pastilles, badge, compteur | test d'événements + modèle |
| 5 | pastille retirée panneau ouvert, le brouillon ne revient pas | test d'événements + modèle |
| 6 | « Tout effacer » panneau ouvert, la vue reste | modèle (période conservée) |
| 7 | fenêtre large et 1 020 pt, titre long, beaucoup de pastilles | captures + tests de disposition |
| 8 | dialogue à trois issues et feuilles annulées | tests de modèle et de session ; feuille réelle et Échap testés ; **dialogue non vu à l'image** (voir §5) |
| 9 | brouillon identique : feuille directement | tests de modèle |
| 10 | mêmes photos qu'avant pour une combinaison connue | assertions de `FilterBarModelTests` inchangées |

## 4. Défauts trouvés pendant l'essai, corrigés

1. Le champ de recherche réécrit parfois **le même texte** (focus pris ou perdu) : `setFilterSearchText` terminait la session du panneau, qui disparaissait toute seule, y compris derrière le dialogue. Garde ajoutée (texte inchangé = pas une saisie) et test `testRewritingTheSameSearchTextOrFocusing…`.
2. Le focus que le système rend au champ pendant qu'une surface se ferme ne termine plus une session **tenue** (seulement une session ouverte).
3. Un `onTapGesture` sur le voile ne réagissait pas à un clic réel : le voile est un `Button` plat.

## 5. Ce qui n'a pas été fait ou n'est pas prouvé

- **Essai à la main avec `./Scripts/run-app.sh`** sur une vraie bibliothèque : non fait (il lirait le catalogue réel). Rien ne dit comment l'en-tête se comporte sur une grande bibliothèque ni sous la charge d'une lecture de mots-clés.
- **VoiceOver** : seuls les libellés et valeurs sont vérifiés (textes purs et marqueurs). Aucune lecture réelle.
- **Souris et clavier physiques** : les événements sont fabriqués et envoyés à `NSWindow.sendEvent`. Le focus visuel après un abandon (retour sur « Filtres ») n'est vérifié que par jeton et par « la grille ne le vole pas » ; l'anneau n'a pas été regardé.
- **Dialogue des trois choix** : la feuille est vérifiée (trois boutons, Échap = Annuler), mais `screencapture -l` ne capture pas une feuille système ; aucune image du dialogue.
- **Sombre uniquement** : aucune variante de thème testée.
- Les menus « Trier » et « Affichage » de la maquette `filtragecompact.png` ne font pas partie de la slice (FR-007) : volontairement absents.

## 6. Écarts assumés par rapport à la spécification

- Le panneau est aligné sur le **bord droit de l'en-tête**, non sur le bouton « Filtres » : l'ancrage de position du bouton n'arrivait pas à l'overlay à travers le `FlowLayout`. « Filtres » est toujours au bout de sa ligne à ces largeurs.
- Pas de croix en haut du panneau (la maquette en montre une) : « Fermer », Échap et le voile suffisent.
- Le bouton d'enregistrement du panneau porte le marqueur `save-smart-collection-panel` ; celui de l'en-tête garde `save-smart-collection`.
- Le nom de la bibliothèque est en 18 pt au lieu de 22 pt ; les mentions d'état (indisponible, lecture des mots-clés, synchronisation) ont leur ligne propre sous le nom, seulement quand elles ont un texte.
- Un `Mots-clés` déployé garde la liste en mémoire tant que le panneau est ouvert ou tenu ; `releaseKeywordList` la libère sans toucher au focus (les anciens `openKeywordList` / `closeKeywordList` sont conservés pour les tests existants).
