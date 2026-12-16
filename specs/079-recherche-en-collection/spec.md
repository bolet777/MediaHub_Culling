# Feature Specification: Enregistrer une recherche par contenu comme collection

**Feature Branch**: `079-recherche-en-collection` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-16

**Status**: Spec validée par l'auteur le 2026-12-16 (réponses à Q1, Q2, Q3 intégrées). Implémentée le 2026-12-16, tests automatisés verts, **validée à la main par l'auteur le 2026-12-16** ([verification.md](verification.md)) ; bandeau « rien ne ressort » non observé à la main.

**Input**: décision de l'auteur du 2026-12-16, après l'étude des options A (collection figée) et B (collection intelligente) : « On part sur A ». Une recherche par contenu ne peut aujourd'hui devenir ni une collection intelligente, ni une collection manuelle. Cette slice permet la seconde.

## Principe

La collection créée est une **collection manuelle ordinaire** (`kind = 'manual'`, slice 005). Elle contient les photos que la personne a vues au moment de l'enregistrement. Elle ne se réévalue jamais. Le texte de la requête est conservé avec elle comme **information de provenance** : il ne sert à rien dans cette slice, et il ne la rend pas intelligente.

Ce qui ne change pas :

- les collections intelligentes : `CollectionRule`, versions 1 et 2, `createSmartCollection`, `FilterCriteria` restent intacts ;
- le classement : `ContentRanking`, `ExactScan`, la coupe de 200, le seuil du bandeau ;
- la recherche par photo similaire (slice 059).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Enregistrer tous les résultats affichés (Priority: P1)

Une recherche par contenu « chien sur la plage » montre 200 photos. La personne choisit « Enregistrer comme collection… », garde le choix « Tous les résultats affichés » et le nom proposé « chien sur la plage », puis valide. Une collection manuelle « chien sur la plage » apparaît dans la barre latérale avec ces 200 photos. Un message dit combien de photos ont été ajoutées.

**Why this priority**: c'est le besoin exprimé.

**Independent Test**: un test de `AppModel` qui lance une recherche avec un classement fixé (encodeur de texte et corpus de test), déclenche l'action, valide la feuille, puis lit les membres dans le catalogue.

**Acceptance Scenarios**:

1. **Given** une recherche par contenu avec un résultat affiché et sans bandeau « rien ne ressort », **When** la personne enregistre avec « Tous les résultats affichés », **Then** la collection manuelle contient exactement les entrées affichées : leur nombre est celui de la fenêtre d'affichage (`displayWindow.visibleCount`), pas celui des entrées éligibles.
2. **Given** la personne a cliqué « 200 de plus » et 400 entrées sont affichées, **When** elle enregistre tous les résultats, **Then** les 400 sont membres.
3. **Given** une entrée affichée est un couple DNG + JPEG, **When** elle est enregistrée, **Then** les deux fichiers du couple sont membres. C'est la même règle que le glisser-déposer (slice 027) et l'ajout groupé (slice 011), via `BrowsePublication.expand`.
4. **Given** l'enregistrement a réussi, **Then** la vue reste sur la recherche, la sélection ne change pas, et la nouvelle collection n'est pas ouverte d'office (comme « Nouvelle collection » de la slice 005).

### User Story 2 - Enregistrer seulement la sélection (Priority: P1)

Parmi les résultats, la personne sélectionne 12 photos. Elle choisit « Enregistrer comme collection… », puis « Seulement la sélection (12) ». La collection contient ces 12 photos.

**Independent Test**: même montage que l'US1, avec une sélection multiple posée avant l'action.

**Acceptance Scenarios**:

1. **Given** une sélection de 12 entrées parmi les résultats, **When** la personne enregistre « Seulement la sélection », **Then** la collection contient ces 12 entrées et aucune autre. La cible est fixée **à l'ouverture de la feuille** (règle de la slice 011) : une sélection changée pendant que la feuille est ouverte ne change pas ce qui est enregistré.
2. **Given** aucune photo n'est sélectionnée, **Then** le choix « Seulement la sélection » est désactivé, et « Tous les résultats affichés » est choisi.
3. **Given** une seule photo sélectionnée, **Then** le choix est disponible et l'enregistrement crée une collection d'une photo.
4. **Given** il y a une sélection, **Then** le choix proposé par défaut reste « Tous les résultats affichés ». La personne choisit la sélection explicitement.

### User Story 3 - Nom par défaut tiré de la requête (Priority: P2)

**Acceptance Scenarios**:

1. **Given** la requête « chien sur la plage », **When** la feuille s'ouvre, **Then** le champ de nom contient « chien sur la plage », tout le texte sélectionné, pour qu'une frappe le remplace.
2. **Given** une requête de plus de 80 caractères, **Then** le nom proposé est coupé à 80 caractères Unicode (`CollectionName.maxLength`), sans espace final.
3. **Given** le nom proposé est déjà pris dans la bibliothèque (même clé `CollectionName.key`), **Then** la feuille reste ouverte avec le message existant « nom déjà pris ». Aucun suffixe n'est ajouté automatiquement : c'est la règle des collections depuis la slice 004.
4. **Given** la personne efface le nom, **Then** le message existant « nom vide » s'affiche et rien n'est créé.

### User Story 4 - Pas d'enregistrement quand rien ne ressort (Priority: P1)

**Acceptance Scenarios**:

1. **Given** le bandeau « rien ne ressort » masque les résultats (`ContentSearchWeakMatchPresentation.Output.gridDimmedForWeakMatch == true`), **Then** le bouton est désactivé.
2. **Given** la personne a cliqué « Afficher quand même » et la grille n'est plus estompée, **Then** le bouton est **disponible**, même si le bandeau reste visible (décision Q1).
3. **Given** une recherche en préparation, en cours, refusée ou en échec, ou aucune recherche active, **Then** l'action est désactivée.
4. **Given** une recherche dont le résultat est vide (0 entrée éligible), **Then** l'action est désactivée. Dans ce cas la grille garde les photos non classées (repli constaté par CT-4b) : elles ne doivent jamais être enregistrées.
5. **Given** le classement n'est pas appliqué à la grille (garde FR-014), **Then** l'action est désactivée.

### User Story 5 - Message de fin (Priority: P2)

**Acceptance Scenarios**:

1. **Given** l'enregistrement a réussi, **Then** un message non modal (`groupResult`, même zone que l'ajout groupé) dit « 200 photos ajoutées à « chien sur la plage » », avec les variantes de pluriel du catalogue en fr et en en.
2. **Given** une photo a disparu du catalogue entre l'ouverture de la feuille et la validation, **Then** elle n'est pas ajoutée. Le message dit le nombre ajouté et le nombre introuvable, comme `GroupActionText.addResult`.
3. **Given** l'écriture échoue (erreur du catalogue), **Then** rien n'est créé (aucune collection vide), et un message non modal donne la cause.

### Edge Cases

- **Photos non analysées** : elles ne sont jamais dans le classement (`IneligibleReason`), donc jamais affichées comme résultats, donc jamais enregistrées. Un test de caractérisation le vérifie avant tout changement.
- **Recherche combinée avec un filtre** (décisions, étoiles, mot-clé, nom, format) ou ouverte dans une collection : le classement porte sur la vue filtrée. On enregistre ce qui est affiché, donc l'intersection. Le filtre n'est **pas** enregistré.
- **L'index change pendant que la feuille est ouverte** (analyse en cours, l'ordre bouge) : la cible fixée à l'ouverture fait foi.
- **Changement de bibliothèque pendant que la feuille est ouverte** : la feuille se ferme et rien n'est créé (même garde que `.createManual`).
- **Renommage ultérieur** : le texte de requête conservé ne change pas.
- **Ajout ou retrait ultérieur de photos** : la collection se comporte comme toute collection manuelle.
- **Suppression de la collection** : le texte de requête disparaît avec elle.
- **Volume** : au plus quelques milliers d'identifiants (fenêtre d'affichage). Une écriture dans une transaction, comme `addSelection`. Pas de travail lourd ajouté sur le thread principal.

## Requirements *(mandatory)*

### Fonctionnel

- **FR-001** : un bouton « Enregistrer comme collection… » est proposé dans la ligne d'état de la recherche par contenu, et **seulement là** : pas d'entrée dans le menu contextuel de la grille, pas de raccourci (décision Q2). Il est actif quand la recherche montre un résultat non vide que le bandeau « rien ne ressort » ne masque pas.
- **FR-002** : l'action ouvre une feuille avec : le champ de nom, et deux choix exclusifs, « Tous les résultats affichés (n) » et « Seulement la sélection (m) ». Les nombres sont des **fichiers**, après expansion des couples, pour annoncer ce qui sera écrit.
- **FR-003** : la cible (liste ordonnée d'identifiants de photos) est calculée **à l'ouverture de la feuille** et conservée dans le brouillon. « Tous » : les entrées affichées par la grille (`browseEntries`), dans l'ordre d'affichage, expansées ; la garde FR-014 garantit qu'elles sont toutes classées. « Sélection » : `actionTargetPhotoIDs()`.
- **FR-004** : le nom par défaut est le texte de la requête (`ContentQuery.text`) normalisé par `CollectionName.normalized` et coupé à `CollectionName.maxLength`.
- **FR-005** : la validation crée la collection manuelle **et** ajoute toutes les photos dans **une seule transaction** : tout ou rien. Si une photo est d'une autre bibliothèque, rien n'est écrit (règle de `addPhotos`). Si une photo est introuvable, elle est comptée `missing`, sans annuler le reste (règle de `addPhotos`).
- **FR-006** : le texte de la requête est enregistré avec la collection, dans une nouvelle colonne nullable `cull_collection.source_query` (migration `v23-collection-source-query`). Il est `NULL` pour toute collection existante et pour toute collection créée autrement. La forme est exactement `ContentQuery.text`, sans normalisation supplémentaire. Aucun écran ne le montre dans cette slice. Texte seul : ni identifiant d'espace de vecteurs, ni autre donnée de la recherche (décision Q3).
- **FR-007** : l'action et la validation sont refusées dans les états de l'US4. Si l'état change pendant que la feuille est ouverte (bandeau apparu, recherche retirée), la validation n'en tient pas compte : la cible a été fixée sur un résultat qui était enregistrable à l'ouverture.
- **FR-008** : le message de fin donne le nombre ajouté (et le nombre introuvable s'il y en a), via `L10n` avec des variantes de pluriel. Aucune chaîne en dur.
- **FR-009** : rien de cette slice n'écrit dans un fichier image, ni dans `src_*`, `dk_*`, `ai_*`, ni dans l'index sémantique.

- **FR-014** (garde, ajoutée après CT-4b) : le bouton n'est actif que si le classement est **effectivement appliqué** à la grille : au moins une entrée classée, et chaque entrée affichée appartient au préfixe classé `rankedEntries.prefix(displayWindow.visibleCount)`. Sinon (0 éligible, ou classement sans intersection avec la vue, deux replis de `applyContentSearchRankingIfNeeded` qui laissent la grille non classée), il est désactivé. La même garde est réévaluée à l'ouverture de la feuille.

### Architecture

- **FR-010** : `CullingCore` : la migration v23 et une méthode de création remplie, par exemple `createManualCollection(libraryID:name:addingPhotoIDs:sourceQuery:at:)`. Elle réutilise `insertMember` et la même logique que `addPhotos` dans la même transaction `pool.write`. La signature existante `addingPhotoID:` reste inchangée.
- **FR-011** : `PhotoCollection` expose `sourceQuery: String?`, lu par `collection(from:)`. `CollectionRule` n'est pas touché.
- **FR-012** : un nouveau cas de brouillon `.createFromContentSearch(libraryID:, query:, allIDs:, selectionIDs:)` dans `CollectionDraft.Mode`. Le choix courant est dans le brouillon.
- **FR-013** : les lectures (disponibilité, cibles) vont dans un fichier d'extension dédié, `AppModel+ContentSearchCollection.swift`, et les règles pures (disponibilité, nom proposé) dans `ContentSearchCollectionPlan.swift`, testables sans interface. *Écart constaté à l'implémentation* : `collectionDraft` et `groupResult` sont `private(set)` ; l'ouverture de la feuille, le choix et la validation (environ 45 lignes) restent donc dans `AppModel.swift`, à côté de `beginCreatingManualCollection` et dans `submitCollectionDraft`, plutôt que d'ouvrir ces setters.

## Tests

### Caractérisation d'abord (sur le code actuel, avant toute modification de `Sources/`)

Ces tests décrivent le comportement existant que la slice va consommer. Ils doivent passer **avant** l'implémentation, et rester verts après.

- **CT-1 Résultats affichés** : avec un corpus de test et un classement fixé, les entrées publiées dans `browseEntries` pendant une recherche sont exactement `rankedEntries.prefix(displayWindow.visibleCount)`, dans l'ordre du rang. Après `showTwoHundredMoreEntriesIfPossible()`, la fenêtre s'agrandit d'autant.
- **CT-2 Sélection seule** : pendant une recherche, `actionTargetPhotoIDs()` rend exactement la sélection posée (expansée pour les couples), dans l'ordre d'affichage, et rien d'autre.
- **CT-3 Recherche combinée avec un filtre** : avec un filtre de décision (ou de format) actif, le classement ne porte que sur les entrées du filtre. Une photo hors filtre mais proche de la requête n'est pas dans les résultats affichés.
- **CT-4 Photos non analysées absentes** : une photo sans vecteur valide (`pending`, `notIndexed`, `stale`) n'est pas dans les entrées affichées. Elle est comptée dans `CoverageReport.ineligible`.
- **CT-4b Rien d'analysé** (constat du 2026-12-16) : l'état est `.result` à 0 éligible et la grille garde **toutes** les entrées non classées. L'hypothèse « la grille ne montre que des photos classées » ne tient pas dans ce cas, d'où la garde FR-014.

### Tests de la slice

- **T-US1** : enregistrer tous les résultats donne une collection manuelle aux membres attendus, couples compris ; la vue reste sur la recherche.
- **T-US2** : enregistrer la sélection ; cible figée malgré un changement de sélection après l'ouverture ; choix désactivé sans sélection.
- **T-US3** : nom par défaut, coupure à 80, nom pris (feuille reste ouverte), nom vide.
- **T-US4** : bouton indisponible tant que le bandeau masque les résultats, sans résultat, sans recherche ; disponible après « Afficher quand même ».
- **T-Garde** : dans la situation de CT-4b (rien d'analysé, grille non classée), le bouton est indisponible et l'ouverture de la feuille ne fait rien.
- **T-Emplacement** : le menu contextuel de la grille ne propose pas l'action.
- **T-US5** : message ; photo disparue entre ouverture et validation comptée introuvable.
- **T-Catalog** : création remplie en une transaction ; photo d'une autre bibliothèque, alors rien n'est créé ; `source_query` lu et écrit ; `NULL` pour une collection créée autrement ; migration v23 sur un catalogue v22 existant, sans perte.
- **T-Non-régression** : les tests existants des collections intelligentes (004, 024) et manuelles (005, 011, 027) passent sans modification.
- **T-L10n** : les nouvelles clés existent en fr et en en, pluriels compris.

## Success Criteria *(mandatory)*

- **SC-001** : CT-1 à CT-4 sont écrits et verts sur le code actuel, avant le premier changement de `Sources/`.
- **SC-002** : une mutation qui enregistrerait les entrées éligibles au lieu des entrées affichées fait échouer T-US1. Une mutation qui enregistrerait la sélection courante au lieu de la cible figée fait échouer T-US2. Une mutation qui ouvrirait l'action tant que le bandeau masque les résultats fait échouer T-US4.
- **SC-003** : aucun fichier lié aux collections intelligentes ne change : `CollectionRule`, `FilterCriteria`, `createSmartCollection`, `applyRule`.
- **SC-004** : `./Scripts/test.sh full` vert.
- **SC-005** : validation manuelle par l'auteur, à distinguer des tests : recherche réelle, enregistrement « tous », enregistrement « sélection », bandeau qui bloque, relance de l'application avec la collection conservée.

## Hors périmètre

- Collection intelligente sémantique (option B), réévaluation, seuil d'appartenance.
- Affichage du texte de requête conservé, ou « relancer la recherche » depuis la collection.
- Enregistrement du filtre actif, de l'espace de vecteurs ou de l'ordre du classement avec la collection.
- Enregistrer depuis la recherche par photo similaire (slice 059).
- Ajouter les résultats à une collection manuelle **existante**. L'ajout groupé (slice 011) le permet déjà pour la sélection.

## Décisions de l'auteur (2026-12-16)

- **Q1** : on ne bloque pas après « Afficher quand même ». L'enregistrement est bloqué seulement tant que le bandeau masque les résultats (`gridDimmedForWeakMatch`).
- **Q2** : uniquement le bouton dans la ligne d'état de la recherche par contenu. Pas d'entrée dans le menu contextuel.
- **Q3** : texte seul dans `source_query`, pas d'identifiant d'espace de vecteurs.
- Validés tels quels : fenêtre visible, couples complets, liste figée à l'ouverture, transaction unique, colonne `source_query`, nom déjà pris sans suffixe, pas d'ouverture automatique de la collection.
