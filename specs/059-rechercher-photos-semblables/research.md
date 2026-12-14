# Recherche et décisions : Rechercher des photos semblables

**Date** : 2026-12-14. Phase 0 du plan. Les constats ont été relus dans le code livré par les slices 039, 041, 042, 043 et 046. Aucune question technique non résolue ne reste.

## 0. Point de départ vérifié

| Constat | Emplacement | Conséquence |
|---|---|---|
| Le résultat filtré est reconstruit avant le classement sémantique. | `AppModel.recomputeDisplayedPhotos`, `buildBrowseSnapshotForContentSearch` dans `MediaHubCullingApp.swift` | La recherche par photo doit recevoir ce même snapshot, après retrait de la recherche texte. |
| Le corpus FP16, sa limite et son jeton d’invalidation existent. | `SemanticSearchCorpus`, `ContentSearchCorpusCache` | Aucun index ni cache persistant nouveau. |
| `ContentRanking.rank` revalide chaque entrée avec `servedEmbeddingRecord`, puis appelle `ExactScan.topK`. | `Sources/CullingMedia/ContentRanking.swift` | Les règles d’espace actif, de péremption, de bibliothèque et de couple sont réutilisables. |
| La coupe visible de la recherche texte est 200 et le contrôleur calcule un verdict weak-match. | `SearchCut`, `ContentSearchDisplayWindow`, `ContentSearchController` | La session photo ne doit pas réutiliser ces choix. |
| Un couple groupé a l’identité de son JPEG ; un DNG séparé n’a pas de vecteur propre. | `BrowseEntry`, `ContentRanking.coupleIneligibleReason` | Le JPEG est naturellement la référence ou candidate d’un couple groupé. |
| La grille AppKit n’a pas de menu contextuel par vignette. | `PhotoGrid`, `PhotoGridView` dans `PhotoGrid.swift` | Le menu doit capturer l’identité de la cellule cliquée, pas la sélection. |
| Les chips et le tri de session sont aujourd’hui liés à `isContentSearchActive`. | `AppModel.FilterChip`, `filterChips`, `contentSearchSessionSort`, `FilterBar.swift` | Il faut représenter une session de proximité plus générale et garder les deux recherches mutuellement exclusives. |

## 1. Décisions

### R1 — Une session image-only distincte de la recherche texte

- **Décision** : créer un contrôleur `SimilarPhotoSearchController` responsable de la référence, de la génération monotone, du travail annulable et de l’état publié. Il reçoit directement un vecteur d’image déjà servi.
- **Raison** : `ContentSearchController` prépare et appelle la tour de texte, applique `ContentWeakMatchPolicy` et gère une fenêtre paginée de 200. Ces trois comportements sont explicitement interdits pour la 059.
- **Alternatives considérées** :
  - étendre `ContentSearchController` avec un mode image : écarté, car les dépendances texte deviendraient faciles à appeler accidentellement et les états weak-match compliqueraient le contrat ;
  - effectuer le calcul directement dans la vue : écarté, car la génération, l’annulation et les tests hors fenêtre seraient perdus.

### R2 — Réutiliser le classement exact, avec une coupe paramétrable

- **Décision** : ajouter à `ContentRanking.rank` une limite de résultat explicite, par défaut égale à la coupe existante de 200. La 059 passe 30. La référence est retirée du tableau d’entrées avant l’appel.
- **Raison** : `ExactScan.topK` offre déjà le produit scalaire exact et le départage stable. Filtrer la référence en amont donne un `CoverageReport` honnête : son total décrit les candidates, pas la référence volontairement exclue.
- **Alternatives considérées** :
  - changer `SearchCut.limit` de 200 à 30 : écarté, régression de la recherche texte ;
  - demander 200 puis prendre les 30 premières : écarté, calcul inutile et `shown` faux dans la couverture ;
  - ajouter une raison `referenceExcluded` aux non-éligibles : écarté, la référence n’est pas une candidate non analysée.

### R3 — Figer l’identité et les octets du vecteur de référence

- **Décision** : au déclenchement, résoudre l’entrée cliquée avec `servedEmbeddingRecord`, décoder son vecteur et conserver l’identité, le nom, l’identifiant de bibliothèque, l’espace, la liaison source et les nombres du vecteur dans la session. Un changement de filtre réutilise exactement ce vecteur.
- **Raison** : « référence fixe » signifie que parcourir ou filtrer ne choisit pas une nouvelle photo et ne recharge pas une autre représentation. La liaison conservée permet de vérifier que le fichier n’a pas changé avant publication.
- **Alternatives considérées** :
  - relire le vecteur à chaque filtre : écarté, car une réanalyse concurrente pourrait changer la référence pendant la session ;
  - conserver seulement l’identifiant : écarté, insuffisant pour garantir une requête stable.

### R4 — Revalider avant toute publication

- **Décision** : juste avant de publier, vérifier que la bibliothèque et l’espace actif sont toujours ceux de la session et que `servedEmbeddingRecord` de la référence concorde encore avec la liaison figée. Les candidates sont revalidées par `ContentRanking`. Un échec invalide la génération et n’affiche pas l’ancien résultat.
- **Raison** : le corpus peut contenir une ancienne ligne valide alors qu’un fichier a changé pendant le balayage.
- **Alternatives considérées** :
  - se fier uniquement au jeton du corpus : écarté, il décrit les écritures de l’index, pas un remplacement de fichier observé par le catalogue ;
  - publier puis corriger : écarté, un résultat périmé aurait déjà remplacé la galerie.

### R5 — Filtrer d’abord, sans la page texte

- **Décision** : au démarrage photo, terminer la recherche texte puis reconstruire le snapshot de la vue et des autres filtres. Sur un changement ultérieur de vue ou de filtre, refaire ce snapshot et reclasser avec le vecteur figé.
- **Raison** : `buildBrowseSnapshotForContentSearch` contient déjà l’ordre correct vue → filtres → `BrowsePublication`. La fenêtre de recherche texte est une présentation, pas un filtre candidat de la 059.
- **Alternatives considérées** :
  - classer `displayedPhotos` telles quelles : écarté, elles peuvent être limitées à la page texte ;
  - ajouter la recherche photo à `FilterCriteria` : écarté, elle n’est ni persistable ni une règle de collection intelligente.

### R6 — Capturer la cellule du clic droit

- **Décision** : le menu contextuel AppKit détermine l’`indexPath` sous l’événement, capture l’identité de cette entrée dans l’action et la transmet à `AppModel`. Il ne lit jamais `selectedPhotoID` au moment de l’action.
- **Raison** : AppKit peut modifier la sélection pendant l’ouverture d’un menu, et une sélection multiple ne dit pas quelle vignette a été cliquée.
- **Alternatives considérées** :
  - menu SwiftUI autour de la grille entière : écarté, il ne fournit pas naturellement l’identité précise de la cellule AppKit ;
  - prendre la photo principale de la sélection : contraire à FR-002.

### R7 — Une seule session de proximité active

- **Décision** : introduire un état agrégé pour le chrome et le tri (`content` ou `similarPhoto`, jamais les deux). Démarrer l’un termine l’autre avant tout snapshot. Retirer la pastille, « Tout effacer » ou changer de bibliothèque termine la session photo et invalide sa génération.
- **Raison** : les propriétés actuelles `isContentSearchActive` et `contentSearchSessionSort` pilotent plusieurs zones. Une exclusion mutuelle localisée évite des combinaisons implicites.
- **Alternatives considérées** :
  - conserver deux contrôleurs actifs mais n’en afficher qu’un : écarté, risque de publication tardive cachée ;
  - cumuler les rangs texte et image : explicitement hors V1.

### R8 — Messages propres à la comparaison, sans politique texte

- **Décision** : une ligne d’état dédiée publie seulement : calcul en cours, jusqu’à 30 entrées comparées, couverture partielle, aucune autre candidate analysée, référence à analyser, ou erreur structurée. Aucun score, verdict weak-match, atténuation ni pagination.
- **Raison** : la 046 a étalonné une politique texte ; la réutiliser pour image→image n’aurait aucune justification.
- **Alternatives considérées** :
  - réutiliser `ContentSearchStatusLineComposer` : écarté, il inclut les notions de requête texte, couverture à 20 %, weak-match et « Afficher 200 de plus » ;
  - ne rien dire sur l’index partiel : contraire à FR-014.

### R9 — Le renvoi vers l’analyse n’analyse rien

- **Décision** : si la référence n’a pas de vecteur servi, publier un état `referenceNeedsAnalysis`. Son action ouvre le mode/panneau d’analyse de contenu existant. Seul le geste d’analyse déjà livré peut ensuite appeler `startSemanticIndexing`.
- **Raison** : l’analyse d’une bibliothèque est longue et explicitement déclenchée depuis la 041/042.
- **Alternatives considérées** :
  - indexer seulement la référence : hors périmètre et nouveau parcours ;
  - lancer l’analyse de bibliothèque : interdit par FR-015.

### R10 — Aucun stockage nouveau

- **Décision** : la référence, le vecteur, la génération, le résultat et la couverture restent en mémoire. La session se termine au changement de bibliothèque et n’est pas restaurée au relancement.
- **Raison** : la demande n’exige aucun historique ; persister la requête obligerait à gérer son espace et sa péremption au démarrage.
- **Alternatives considérées** :
  - table ou préférence de dernière référence : écartée, migration et complexité sans valeur V1 ;
  - nouvel index image-image : écarté, `ExactScan` répond déjà au besoin.

## 2. Risques résiduels

| Risque | Protection prévue |
|---|---|
| Des usages de `isContentSearchActive` restent spécifiques au texte. | Audit des appels ; propriété agrégée pour tri, chips, en-tête, sauvegarde de collection et grille. |
| Le menu contextuel change involontairement la sélection. | Test AppKit avec clic droit sur une cellule non principale et sélection multiple ; seule la référence capturée compte. |
| Un DNG séparé semble analysable grâce au JPEG voisin. | Résolution par l’identité de l’entrée ; aucun transfert du vecteur JPEG au DNG séparé. |
| Le compteur partiel inclut la référence ou des entrées hors filtres. | Retrait de la référence avant `ContentRanking`; invariant de `CoverageReport` testé. |
| Une génération ancienne publie après retrait de pastille. | Génération monotone, annulation du `WorkScope`, garde `generation == latestGeneration`. |
| La localisation réintroduit des littéraux. | `SimilarPhotoSearchText` via `L10n`, parité fr/en et cliquet de littéraux existants. |

## 3. Conclusion de Phase 0

Tous les choix techniques nécessaires sont tranchés. La slice ne requiert ni nouvelle dépendance, ni migration, ni amendement constitutionnel. La conception détaillée est dans [data-model.md](data-model.md) et [contracts/](contracts/).
