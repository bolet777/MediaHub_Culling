# Vérification : barre de filtres combinables (slice 024)

**État au 2026-12-04** : implémentée, **essayable**, **non validée à la main**. Commit et push non faits, à la demande de Cyril.

## Tests automatisés

Passe complète finale : **1 500 tests** (`MediaHubCullingTests` 621, `CullingMediaTests` 522, `CullingCoreTests` 357), **52 ignorés** (comme avant), **0 échec** ; `swift build` réussi. La slice ajoute **27 tests** : aucune campagne de mutations (non demandée).

| Fichier | Ce qu'il prouve |
|---|---|
| `CullingCoreTests/FilterCriteriaTests.swift` (15) | ET entre catégories, OU dans les décisions et les formats, « Sans décision » ; nom (fichier seul, casse, accents, extension) ; formats par famille ; note calculée seulement si les étoiles sont filtrées ; texte de règle stable (aller-retour pour dix combinaisons) ; **mot-clé seul = version 1 octet pour octet** ; lecteur v2 strict (16 refus) ; création, relecture après réouverture, nombre vivant (décision, note), **nombre égal à la liste de l'écran**, v1 ni réécrite ni convertie, règle v2 illisible conservée et renommable, critères vides et nom pris : rien d'écrit. |
| `MediaHubCullingTests/FilterBarModelTests.swift` (10) | combinaisons, compteur et ordre des chips ; retrait chip par chip ; « Tout effacer » garde la période ; sélection masquée retirée, visible conservée ; décision dans la grille filtrée (avance avant que la photo ne sorte, sans avance la sélection se vide) ; focus : la frappe ne rend jamais le clavier à la grille, Entrée oui ; enregistrement (nom vide refusé, collection devenue la vue, chips effacées, contenu qui évolue, « Tout effacer » dans la collection) puis **relancement** (même règle, même nombre, mêmes photos) ; ancienne collection par mot-clé intacte ; changement de bibliothèque remet la barre à zéro ; filtrer n'écrit rien (fichiers, décisions, collections). |
| `MediaHubCullingTests/FilterBarLayoutTests.swift` (2) | à 1020 × 640 : tous les contrôles et toutes les chips restent dans la fenêtre, avec les quatre décisions, étoiles, nom, deux formats ; largeur minimale inchangée ; pas de bouton d'enregistrement sans critère ni dans une période ; grille rendue après « Tout effacer ». |

Les photos et catalogues sont **temporaires** (dossiers `culling-*` supprimés en fin de test). Aucun original, sidecar ni catalogue personnel touché. L'agent a regardé deux captures hors écran de la fenêtre minimale ; ce n'est pas la validation de Cyril.

## Test existant modifié (règle changée, une seule fois)

`StarLayoutTests.testTheStarButtonAndTheClearControlFitTheMinimumWindow` : le bouton « Étoiles » de la barre écrit maintenant `filters.stars` (critère de la barre) et non la vue Note. Les assertions « le bouton lit *Sans note* / *Au moins 5 étoiles* après `applyNoteFilter` » deviennent « le bouton reste *Étoiles* » (la vue Note garde sa propre barre et son retrait, toujours testés), et les mêmes lectures sont vérifiées après `setStarFilter(.atLeast(5))`, avec `clearAllFilters()` pour revenir. Les contrôles de taille de fenêtre sont inchangés. Aucun autre test existant n'a été modifié ; `SidebarPresentationTests`, `CollectionLayoutTests`, `KeywordLayoutTests`, `ViewerLayoutTests`, `CollectionModelTests`, `KeywordFilterTests`, `NoteFilterModelTests`, `ScopeTransition*`, `RelaunchTests`, `CollectionCatalogTests` passent sans changement.

## Texte modifié

`CollectionText.save` devient « Enregistrer comme collection intelligente… » et `createHelp` parle de combinaison de filtres (les tests de présentation exigent toujours « Enregistrer comme collection »).

## Ce qui n'est pas prouvé

- Le rendu réel sur un vrai écran, les fenêtres flottantes ouvertes (Décisions, Étoiles, Plus de filtres), le survol, VoiceOver, les échelles non entières.
- Les performances sur de très grandes bibliothèques : un nombre de collection combinée relit photos, décisions et notes de la bibliothèque dans la transaction d'observation (une seule fois par relecture, seulement s'il existe une règle v2). Non mesuré.
- Le raccourci clavier d'ouverture des contrôles : aucun, volontairement (les lettres restent des raccourcis de tri).

## Contrôles manuels (cinq au plus)

Lancer `./Scripts/run-app.sh` sur une **bibliothèque d'essai** (copie ou dossier jetable).

1. **Combiner** : Décisions → Conserver et À revoir, Étoiles → Au moins 4 étoiles, un mot-clé. Les chips apparaissent, le compteur dit « n photos sur N », retirer une chip met la grille à jour, « Tout effacer » retire tout sans quitter la vue (essayer aussi dans une année ou un mois).
2. **Décider dans une grille filtrée** : filtre « Sans décision », avance automatique activée, touche P : la photo suivante est sélectionnée, la décidée sort de la grille. Sans avance, la sélection se vide.
3. **Recherche** : taper dans « Rechercher un fichier… » : les lettres ne déclenchent aucun raccourci, la grille suit ; Entrée rend le clavier à la grille et garde le filtre.
4. **Enregistrer** : avec deux critères ou plus, « Enregistrer comme collection intelligente… », donner un nom ; la collection devient la vue, son nombre est celui de la barre latérale ; décider une photo qui entre dans la règle, le nombre bouge. Quitter puis relancer l'application : la collection est là, même nombre.
5. **Anciennes collections** : une collection par mot-clé créée avant s'ouvre comme avant ; ajouter un filtre de la barre puis « Tout effacer » ne la change pas.
