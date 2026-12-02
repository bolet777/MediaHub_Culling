# Analyse d'architecture de MediaHubCulling

Date : 2 décembre 2026. État analysé : commit `58c0952` (slice 010 close), soit 16 300 lignes de source et 1 041 tests.
La slice 011 (sélection multiple) est en cours d'écriture dans le dossier de travail ; son code n'est **pas** analysé ici.

## Verdict

L'architecture est saine et proportionnée au projet : trois modules, une seule dépendance, pas de couche inutile.
Il n'y a pas d'overdesign dans la structure ; le poids est ailleurs (un modèle d'interface unique qui grossit, une fonctionnalité de rapprochement très développée).

Deux défauts sont à corriger, tous deux de performance sur les grandes bibliothèques, et tous deux mesurés :

- changer de vue (filtre, collection, personne, période) fige l'interface **4,5 s** à 50 000 photos ;
- la découverte et la lecture des mots-clés écrivent dans le catalogue par trop petites transactions, ce qui coûte **17 s** au lieu de 1 s pour redécouvrir 20 000 photos inchangées, et **281 s** au lieu de 9 s pour ranger leurs mots-clés.

Les deux se corrigent sans toucher à l'architecture : six fonctions modifiées, deux ajoutées (code complet en section 5).

## 1. Ce que fait le projet (5 lignes)

1. Application macOS native (Swift, SwiftPM, macOS 14+, sandbox) pour trier des photos : retenir, écarter, à revoir. Elle ne lit que des images (JPEG, HEIC, PNG, TIFF, GIF, WebP) ; ni RAW ni vidéo.
2. Elle ne modifie jamais les fichiers : dossiers ouverts en lecture seule, tout ce qu'elle sait est dans un catalogue SQLite à part.
3. Trois modules à dépendances à sens unique : `CullingCore` (modèle, règles pures, catalogue GRDB) ← `CullingMedia` (découverte, métadonnées, miniatures, images) ← `MediaHubCulling` (SwiftUI, grille et vue agrandie AppKit).
4. Flux : dossier choisi → `LibraryDiscovery` écrit les photos par lots → `KeywordIndexer` lit mots-clés et personnes → les observations GRDB publient vers `AppModel` → les vues se redessinent.
5. Une seule dépendance externe (GRDB 7). Le catalogue sépare les tables dérivées des fichiers (`src_`) des données de l'utilisateur (`cull_`).

## 2. Méthode et limites

J'ai lu la structure, le point d'entrée (`MediaHubCullingApp.swift`), `Package.swift`, les trois modules, `docs/README.md`, `Tests/README.md` et la constitution du projet.

Les mesures ont été faites sur une **copie jetable** du dépôt, jamais dans le dossier de travail, sur une seule machine (Apple M5 Pro, 64 Go, SSD interne), en build optimisé, avec des données synthétiques.
Elles donnent un ordre de grandeur, pas une garantie.

Ce qui n'a pas été mesuré, et que le document signale à chaque fois :

- aucune vraie bibliothèque, aucun disque lent ou réseau ;
- le coût de lecture des fichiers (ouverture de chaque image à la découverte, lecture des métadonnées) ;
- la mémoire réellement occupée par les miniatures ;
- le coût de redessin de SwiftUI quand `AppModel` publie.

## 3. Évaluation

### Séparation des responsabilités et couplage

Le découpage en modules est bon et il est respecté : `CullingCore` ne connaît ni les fichiers image ni l'interface, `CullingMedia` ne connaît pas l'interface.
Les règles métier sont des types purs, sans catalogue ni AppKit (`PeriodRules`, `RelocationRules`, `ComparePairRules`, `ViewerGeometry`, `KeywordConsolidator`).

Le point faible est dans le module d'interface : `AppModel` porte à lui seul tout l'état de l'application.
Il compte 60 propriétés publiées, 17 abonnements au catalogue et 116 fonctions sur environ 1 870 lignes, et 40 vues l'observent en entier.
Trois sous-contrôleurs existent déjà et sont bien faits (`ViewerController`, `CompareController`, `PreviewController`) : le modèle à suivre est dans le projet.

### Lisibilité et simplicité

Le code est lisible : SQL écrit en clair, noms explicites, commentaires qui disent pourquoi.
Il n'y a ni protocole inutile, ni conteneur d'injection, ni couche « repository » ou « use case » plaquée.

Trois zones sont plus lourdes que le reste :

- le rapprochement des photos déplacées représente environ 3 200 lignes, soit 20 % du source ;
- les 17 fonctions `observeXxx` du catalogue répètent le même gabarit ;
- il reste un peu de code mort et des compteurs de test dans le code de production.

Rien de cela ne demande une réécriture.

### Erreurs, configuration, fichiers

Les écritures de l'utilisateur sont bien traitées : une décision qui échoue affiche un bandeau, sans fenêtre modale, et l'état affiché reste juste.
Les lectures le sont moins : toutes les observations ignorent leurs erreurs (`onError: { _ in }`), et plusieurs `try?` rendent une liste vide à la place d'une erreur.
Dans les deux cas l'interface montre un état faux ou périmé sans le dire.

Il n'y a pas de couche de configuration, et il n'en faut pas : les constantes sont locales et il y a une seule clé `UserDefaults`.

La gestion des fichiers est prudente : lecture seule, signets de sandbox, garde contre un dossier suspect avant tout retrait.

### Performance sur de gros volumes

Le travail lourd est hors du thread principal et annulable (`WorkScope`, `ConcurrencyLimiter`), et la vue agrandie plafonne ses pixels.
Les deux défauts mesurés viennent d'ailleurs : un calcul quadratique dans la grille, et l'interaction entre de petites transactions et les observations du catalogue.

#### Changement de vue dans la grille

`PhotoGridView.update(to:)` calcule la différence entre l'ancienne et la nouvelle liste avec `difference(from:)`, dont le coût est quadratique quand les listes diffèrent beaucoup.
Le calcul se fait sur le thread principal.

Mesure sur la vraie grille, hors écran :

| Photos | Bibliothèque → filtre de 1 % | Filtre → bibliothèque | Après correctif, dans les deux sens |
|---|---|---|---|
| 10 000 | 0,22 s | 0,23 s | 0,01 s au plus |
| 20 000 | 0,79 s | 0,84 s | 0,01 s au plus |
| 50 000 | 4,52 s | 4,49 s | 0,02 s au plus |

L'arrivée de photos pendant la découverte n'est pas touchée (0,03 s pour 500 photos de plus à 50 000, avant comme après).

#### Petites transactions et observations

Chaque transaction d'écriture fait relire leurs requêtes aux observations actives.
`observePhotos` relit **toute** la bibliothèque, et c'est la seule observation sans `.removeDuplicates()` : elle republie donc la liste entière à chaque lot, même si rien n'a changé.

Redécouverte d'une bibliothèque inchangée de 20 000 photos (catalogue seul, sans parcours du dossier), ce qui se produit à chaque lancement et à chaque sélection de bibliothèque :

| Écriture | Sans observation | Avec `observePhotos` | Rappels reçus |
|---|---|---|---|
| Lots de 20 (code actuel) | 0,33 s | 17,05 s | 1 000, soit 20 millions de lignes |
| Lots de 500 | 0,36 s | 1,05 s | 40 |
| Lots croissants 20 → 500, avec `removeDuplicates` (correctif) | 0,29 s | 1,01 s | 0 |

Le coût est quadratique : à 50 000 photos il serait de l'ordre de 100 s avec le code actuel (extrapolé, non mesuré).

Rangement des mots-clés de 20 000 photos, avec les 9 observations de bibliothèque que pose `AppModel.select` :

| Écriture | Durée |
|---|---|
| Une transaction par photo, sans observation | 3,9 s |
| Une transaction par photo, avec les 9 observations (code actuel) | 281,3 s |
| Lots de 50 (correctif) | 8,6 s |
| Lots de 200 | 4,5 s |

Deux réserves sur cette dernière mesure :

- les données synthétiques exagèrent sans doute le coût : chaque photo porte le même mot-clé hiérarchique et deux collections couvrent presque toute la bibliothèque ;
- elle ne compte que le catalogue. La lecture des fichiers s'y ajoute et n'a pas été mesurée.

Le mécanisme exact dans GRDB (l'écrivain ralenti par les relectures) est déduit des mesures, pas démontré.

### Testabilité

C'est le point fort du projet : 1 041 tests, 28 900 lignes de test pour 16 300 de source, tout sur des données synthétiques et temporaires.
Les dépendances passent par les initialiseurs (dossiers, décodeurs, indexeur, préférences, observateur de fichiers), et l'interface se teste dans des fenêtres hors écran.

La seule limite vient de `AppModel` : tester une fonctionnalité demande de monter tout le modèle.

## 4. Constats classés

### 🔴 À corriger

| Constat | Fichier |
|---|---|
| Différence quadratique sur le thread principal à chaque changement de vue : 4,5 s à 50 000 photos | `MediaHubCulling/PhotoGrid.swift`, `PhotoGridView.update(to:)` |
| Découverte écrite par lots de 20 pendant que `observePhotos` relit et republie toute la bibliothèque : 17 s pour 20 000 photos inchangées | `CullingMedia/Discovery.swift`, `scanPhotos` ; `CullingCore/Catalog.swift`, `observePhotos` |
| Mots-clés rangés une photo par transaction pendant que 9 observations relisent leurs requêtes : 281 s pour 20 000 photos | `CullingMedia/KeywordIndexer.swift`, `run` ; `CullingCore/CatalogKeywords.swift`, `writeKeywordRead` |

### 🟠 À améliorer

| Constat | Fichier |
|---|---|
| `AppModel` porte tout l'état : 60 propriétés publiées, 116 fonctions, observé en entier par 40 vues | `MediaHubCulling/MediaHubCullingApp.swift` |
| La vue affichée est décrite par plusieurs propriétés à tenir cohérentes, `ViewScope` n'en est que dérivé | `MediaHubCulling/MediaHubCullingApp.swift` |
| `keywordError` sert de bandeau pour les erreurs de collection, de personne et de filtre : le nom trompe | `MediaHubCulling/MediaHubCullingApp.swift` |
| Les 17 observations ignorent leurs erreurs et répètent le même gabarit | `CullingCore/Catalog*.swift` |
| Des `try?` rendent une valeur vide à la place d'une erreur (`loadedSearch` rend zéro résultat si le catalogue échoue) | `MediaHubCulling/MediaHubCullingApp.swift` |
| Des messages montrent `String(describing: error)` tel quel à l'utilisateur | `CullingMedia/Discovery.swift`, `CullingMedia/KeywordIndexer.swift` |
| Chaque fichier est ouvert à chaque découverte pour savoir s'il est lisible, même inchangé. Coût non mesuré | `CullingMedia/Discovery.swift`, appel de `ImageDecoder.isReadable` |
| La lecture des métadonnées ouvre deux fois le même fichier | `CullingMedia/MetadataReader`, `readImageWithPeople` |
| Cache mémoire des miniatures limité à 800 entrées mais pas en octets ; cache disque jamais purgé. Occupation non mesurée | `CullingMedia/ThumbnailLoader.swift` |
| Aperçu sans limite de décodages simultanés quand une touche reste enfoncée. Non mesuré | `CullingMedia/PreviewImage.swift`, `PreviewCoordinator` |
| Les écritures de décision sont synchrones sur le thread principal : elles attendent la transaction d'écriture en cours | `MediaHubCulling/MediaHubCullingApp.swift`, `decide` |
| Code mort : `WorkScheduler.forEachBatch`, `Catalog.removePhotos` (appelé par les tests seulement), `KeywordIndexer.batchSize` (jamais lu), trois variantes `run*` de la découverte | `CullingMedia/WorkScheduler.swift`, `CullingCore/Catalog.swift`, `CullingMedia/KeywordIndexer.swift`, `CullingMedia/Discovery.swift` |
| Compteurs et journaux de test dans le code de production | `MediaHubCulling/PhotoGrid.swift`, `CullingMedia/ViewerMemoryBudget.swift` |
| Le rapprochement pèse 20 % du source ; `ViewerMemoryBudget` (191 lignes) est élaboré pour le besoin. À ne pas réécrire, à ne plus étendre | `CullingCore/CatalogRelocation*.swift`, `MediaHubCulling/Relocation*.swift` |
| Documentation plus lourde que le code (14 800 lignes de spécifications) ; `docs/README.md` signale lui-même un écart avec `02-architecture.md` | `specs/`, `docs/` |

### 🟢 OK

| Constat | Fichier |
|---|---|
| Trois modules, dépendances à sens unique, une seule dépendance externe | `Package.swift` |
| Catalogue en une classe et ses extensions, SQL lisible, 7 migrations, tables `src_` et `cull_` séparées | `CullingCore/Catalog*.swift` |
| Lecture seule garantie par la sandbox et les signets | `Config/MediaHubCulling.entitlements`, `CullingCore/FolderAccess.swift` |
| Règles métier en types purs, testables sans catalogue ni interface | `CullingCore`, `CullingMedia` |
| Travail lourd hors du thread principal, annulable, résultats périmés écartés | `CullingMedia/WorkScheduler.swift`, `MediaHubCulling/ViewerController.swift` |
| Sous-contrôleurs à responsabilité unique, déjà en place | `ViewerController`, `CompareController`, `PreviewController` |
| Erreurs d'écriture de l'utilisateur affichées sans bloquer | `MediaHubCulling/MediaHubCullingApp.swift` |
| Pas de couche de configuration, et c'est adapté | ensemble du projet |
| Plafond de pixels pour la vue agrandie | `CullingMedia/ViewerImageLoader.swift` |
| Injection par les initialiseurs, fenêtres hors écran, données synthétiques | `Tests/` |

## 5. Les trois changements les plus rentables

Du plus simple au plus impactant. Les deux premiers ont été appliqués ensemble dans la copie jetable : les 1 041 tests existants passent (26 ignorés, comme avant), en build de débogage comme en build optimisé, et les mesures « après » de la section 3 en viennent.
Rien n'a été modifié dans le dossier de travail.

Cette validation porte sur l'état d'avant la slice 011. Pendant l'analyse, la slice 011 a modifié `PhotoGrid.swift` et `MediaHubCullingApp.swift` dans le dossier de travail : les fonctions ci-dessous y sont encore identiques à celles que j'ai remplacées, mais les tests sont à relancer une fois ces changements appliqués par-dessus la slice 011.

### Changement 1 : différence de la grille en une passe

Une fonction, dans `Sources/MediaHubCulling/PhotoGrid.swift`. Le changement de vue passe de 4,5 s à 0,02 s à 50 000 photos.

La différence se calcule par ensembles, en une passe. Au-delà de 2 000 cellules changées d'un coup, ou si une photo a changé de place, la grille est rechargée en entier.

À ajouter dans `PhotoGridView` :

```swift
/// Au-delà de ce nombre de cellules retirées ou ajoutées d'un coup (changement de vue), la grille est
/// rechargée en entier au lieu d'être mise à jour cellule par cellule.
static let maximumBatchedChanges = 2_000
```

Fonction à remplacer :

```swift
/// Met la grille à jour par différence : les cellules conservées ne
/// clignotent pas pendant que la découverte ajoute des photos.
///
/// La différence se calcule en une passe, par ensembles : les deux listes sont dans l'ordre de la
/// bibliothèque, donc les photos communes gardent leur ordre relatif. Si ce n'est pas le cas (une photo a
/// changé de place), ou si le changement est massif (changement de vue), la grille est rechargée.
private func update(to newPhotos: [Photo]) {
    let old = photos
    let oldIDs = old.map(\.id)
    let newIDs = newPhotos.map(\.id)
    if oldIDs != newIDs {
        let oldSet = Set(oldIDs)
        let newSet = Set(newIDs)
        let removals = oldIDs.indices.filter { !newSet.contains(oldIDs[$0]) }
        let insertions = newIDs.indices.filter { !oldSet.contains(newIDs[$0]) }
        let keepsOrder = oldIDs.filter(newSet.contains) == newIDs.filter(oldSet.contains)
        guard keepsOrder, removals.count + insertions.count <= Self.maximumBatchedChanges else {
            photos = newPhotos
            collectionView.reloadData()
            return
        }
        collectionView.performBatchUpdates {
            photos = newPhotos
            collectionView.deleteItems(at: Set(removals.map { IndexPath(item: $0, section: 0) }))
            collectionView.insertItems(at: Set(insertions.map { IndexPath(item: $0, section: 0) }))
        }
    } else {
        photos = newPhotos
    }
    // Même identifiant, état différent (illisible, indisponible, revenue).
    let oldByID = Dictionary(uniqueKeysWithValues: old.map { ($0.id, $0) })
    var changed: Set<IndexPath> = []
    for (index, photo) in newPhotos.enumerated() {
        if let previous = oldByID[photo.id], previous != photo {
            changed.insert(IndexPath(item: index, section: 0))
        }
    }
    if !changed.isEmpty { collectionView.reloadItems(at: changed) }
}
```

Point d'attention : `reloadData()` efface la sélection de la grille. Aujourd'hui la sélection unique est reposée juste après, et la mesure vérifie qu'elle est conservée.
La slice 011 modifie ce même fichier pour la sélection multiple : il faudra y vérifier que **toute** la sélection est reposée après un rechargement.

### Changement 2 : des transactions moins nombreuses

Cinq fonctions modifiées et deux ajoutées, dans quatre fichiers. La redécouverte de 20 000 photos inchangées passe de 17 s à 1 s, le rangement de leurs mots-clés de 281 s à 9 s.

Ce changement touche une décision écrite : `specs/003-photo-keywords/research.md` et la tâche T017 disent « une photo par transaction ».
La garantie qui motivait cette règle est conservée (une photo est rangée en entier ou pas du tout, grâce à un point de sauvegarde par photo), mais la règle elle-même change. C'est à vous de la valider, et le texte de la slice 003 serait à mettre à jour.

Trois effets à connaître :

- les compteurs de l'interface (mots-clés, collections) avancent par à-coups de 50 photos ou de 0,25 s, au lieu de photo par photo ;
- une décision posée pendant la découverte ou la lecture attend la fin du lot en cours : 20 à 25 ms par lot d'après les mesures, durée déduite et non mesurée séparément ;
- un échec du catalogue est signalé à la fin du lot en cours, plus à la photo même. Le nombre de photos rangées annoncé reste exact.

#### 2a. Découverte : lots croissants

Dans `Sources/CullingMedia/Discovery.swift`. Le premier lot garde 20 photos pour que la grille se remplisse tout de suite, puis chaque lot double jusqu'à 500.

À ajouter dans `LibraryDiscovery` :

```swift
/// Taille maximale d'un lot. Le premier lot a `batchSize` photos (la grille se remplit tout de suite), puis
/// chaque lot double jusqu'à ce plafond : une grande bibliothèque s'écrit en une centaine de transactions.
static let maximumBatchSize = 500
```

Fonction à remplacer (trois lignes changent : `batchLimit` déclaré, doublé dans `flush`, comparé dans la boucle) :

```swift
private func scanPhotos(
    library: Bibliotheque, root: URL, progress: @Sendable (Int) -> Void,
    sidecars: inout [SidecarFile], relocation: inout RelocationSummary
) -> DiscoveryOutcome {
    let fileManager = FileManager.default

    // Dossier illisible : on le dit, on ne le prend pas pour un dossier vide.
    var isDirectory: ObjCBool = false
    guard fileManager.fileExists(atPath: root.path, isDirectory: &isDirectory), isDirectory.boolValue else {
        return markUnavailable(.missing, library: library)
    }
    do {
        _ = try fileManager.contentsOfDirectory(atPath: root.path)
    } catch {
        return markUnavailable(
            SystemFolderAccess.isNotFound(error) ? .missing : .inaccessible, library: library
        )
    }

    let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
    var hadErrors = false
    guard let enumerator = fileManager.enumerator(
        at: root,
        includingPropertiesForKeys: keys,
        options: [.skipsHiddenFiles, .skipsPackageDescendants],
        errorHandler: { _, _ in hadErrors = true; return true }
    ) else {
        return markUnavailable(.inaccessible, library: library)
    }

    let prefixes = Self.prefixes(for: root)
    var seen = Set<String>()
    var pending: [DiscoveredPhoto] = []
    var found = 0

    // Slice 008 : identité de la racine relevée à CHAQUE découverte ; photos connues avant le parcours
    // (les lots du parcours en ajoutent), pour l'heuristique du dossier suspect.
    let rootIdentity = observer.rootIdentity(of: root)
    let knownBefore = (try? catalog.photoCount(inLibrary: library.id)) ?? 0
    var pendingObservations: [String: Observation] = [:]
    var identityChanges: [IdentityChange] = []
    var batchLimit = batchSize

    func flush() throws {
        guard !pending.isEmpty else { return }
        identityChanges += try catalog.upsertPhotos(
            pending, inLibrary: library.id, observations: pendingObservations
        )
        found += pending.count
        pending.removeAll(keepingCapacity: true)
        pendingObservations.removeAll(keepingCapacity: true)
        batchLimit = min(batchLimit * 2, max(batchSize, Self.maximumBatchSize))
        progress(found)
    }

    do {
        while let next = enumerator.nextObject() {
            if Task.isCancelled { return .cancelled(found: found) }
            guard let url = next as? URL,
                  let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true else { continue }
            let ext = url.pathExtension.lowercased()
            if ext == "xmp" {
                // Un sidecar n'est jamais une photo : on le note pour la lecture des mots-clés.
                if let relative = Self.relativePath(of: url, prefixes: prefixes) {
                    sidecars.append(SidecarFile(
                        relativePath: PathNormalization.nfc(relative),
                        size: Int64(values.fileSize ?? 0),
                        mtime: (values.contentModificationDate ?? Date(timeIntervalSince1970: 0))
                            .timeIntervalSince1970
                    ))
                }
                continue
            }
            guard SupportedFormats.isSupported(extension: ext),
                  let relative = Self.relativePath(of: url, prefixes: prefixes) else { continue }

            let normalized = PathNormalization.nfc(relative)
            seen.insert(normalized)
            if let observation = observer.observe(fileAt: url, root: rootIdentity, at: Date()) {
                pendingObservations[normalized] = observation
            }
            pending.append(DiscoveredPhoto(
                relativePath: normalized,
                fileExtension: ext,
                byteSize: Int64(values.fileSize ?? 0),
                modifiedAt: values.contentModificationDate ?? Date(timeIntervalSince1970: 0),
                state: ImageDecoder.isReadable(url) ? .present : .unreadable
            ))
            if pending.count >= batchLimit { try flush() }
        }
        if Task.isCancelled { return .cancelled(found: found) }
        try flush()
    } catch {
        return .failed(String(describing: error))
    }

    // Une découverte n'est « complète » que si : non annulée, sans erreur de lecture, volume non
    // contradictoire. L'heuristique du dossier suspect S'AJOUTE à ces contrôles, elle ne les remplace
    // pas. Sinon : aucune ligne retirée, aucun départ, aucun rapprochement (règle R6).
    if Task.isCancelled { return .cancelled(found: found) }
    if hadErrors {
        relocation = RelocationSummary(skipped: .unreadableFolders)
        return .completed(found: found, removed: 0)
    }
    if let stored = library.volumeUUID, let current = rootIdentity.volumeUUID, stored != current {
        relocation = RelocationSummary(skipped: .volumeChanged(current: current))
        return .completed(found: found, removed: 0)
    }
    let suspect = (seen.isEmpty && knownBefore > 0)
        || (knownBefore >= Self.suspectMinimumKnown && seen.count * 2 < knownBefore)
    if suspect, !bypassesSuspectFolderGuard {
        relocation = RelocationSummary(skipped: .suspectFolder(seen: seen.count, known: knownBefore))
        return .completed(found: found, removed: 0)
    }
    do {
        let result = try catalog.reconcileAfterCompleteDiscovery(
            libraryID: library.id, seen: seen, identityChanges: identityChanges
        )
        relocation = result.summary
        return .completed(found: found, removed: result.removed)
    } catch {
        return .failed(String(describing: error))
    }
}
```

#### 2b. Liste des photos : ne publier que si elle change

Dans `Sources/CullingCore/Catalog.swift`. Les autres observations le font déjà.

```swift
public func observePhotos(
    inLibrary libraryId: Int64,
    onChange: @escaping @MainActor ([Photo]) -> Void
) -> CatalogSubscription {
    let observation = ValueObservation
        .tracking { db in try Self.fetchPhotos(libraryId: libraryId, db: db) }
        .removeDuplicates()
    let cancellable = observation.start(
        in: pool, scheduling: .async(onQueue: .main),
        onError: { _ in },
        onChange: { photos in MainActor.assumeIsolated { onChange(photos) } }
    )
    return CatalogSubscription(cancellable)
}
```

#### 2c. Mots-clés : ranger plusieurs photos par transaction

Dans `Sources/CullingCore/CatalogKeywords.swift`. Le corps actuel de `writeKeywordRead` devient `storeKeywordRead`, sans changement de logique, et s'exécute dans la transaction de l'appelant.
`writeKeywordRead` garde sa signature et son comportement.

```swift
/// Range la lecture d'une photo en **une seule transaction** : `src_meta`,
/// `src_sidecar`, `src_keyword` et `src_tag` sont remplacées ensemble. Une
/// interruption laisse la photo avec son état précédent, jamais à moitié lue.
/// N'écrit ni `src_asset` ni `cull_decision`.
///
/// **Une lecture ancienne n'écrase jamais une lecture plus récente** : si
/// `src_meta.read_at` de la photo est postérieur à `read.readAt` (l'instant où
/// la lecture de la photo a commencé), rien n'est écrit et le résultat est
/// `.stale`. La comparaison et l'écriture sont dans la même transaction.
@discardableResult
public func writeKeywordRead(_ read: PhotoKeywordRead, forPhoto photoID: Int64) throws -> KeywordWriteResult {
    let batch = writeKeywordReads([(read: read, photoID: photoID)])
    if let failure = batch.failure { throw failure }
    return batch.results[0]
}

/// Range plusieurs photos lues en **une** transaction : les observations du catalogue ne sont relues
/// qu'une fois pour tout le lot. Chaque photo garde les garanties de `writeKeywordRead` : elle est écrite
/// en entier ou pas du tout (point de sauvegarde par photo).
///
/// Au premier échec, le lot s'arrête : les photos **précédentes** restent rangées, la photo en échec et
/// les suivantes ne sont pas écrites. `results` a une entrée par photo traitée avant l'échec.
public func writeKeywordReads(
    _ reads: [(read: PhotoKeywordRead, photoID: Int64)]
) -> (results: [KeywordWriteResult], failure: Error?) {
    var results: [KeywordWriteResult] = []
    var failure: Error?
    do {
        try pool.write { db in
            for item in reads {
                do {
                    var result = KeywordWriteResult.written
                    try db.inSavepoint {
                        result = try Self.storeKeywordRead(item.read, photoID: item.photoID, db: db)
                        return .commit
                    }
                    results.append(result)
                } catch {
                    // SQLite a annulé toute la transaction (disque plein, par exemple) : rien n'est rangé.
                    guard db.isInsideTransaction else { throw error }
                    failure = error
                    return
                }
            }
        }
    } catch {
        // La transaction elle-même n'a pas pu être validée : rien n'est rangé.
        return ([], error)
    }
    return (results, failure)
}

/// Écriture d'une photo lue, dans la transaction de l'appelant.
private static func storeKeywordRead(
    _ read: PhotoKeywordRead, photoID: Int64, db: Database
) throws -> KeywordWriteResult {
    if read.keywords.contains(where: { $0.container == .image }), read.imageStatus != .read {
        throw KeywordCatalogError.invalidRead("valeurs d'une image non lue")
    }
    if read.keywords.contains(where: { $0.container == .sidecar }),
       !read.sidecars.contains(where: { $0.state == .ok }) {
        throw KeywordCatalogError.invalidRead("valeurs d'un sidecar qui n'est pas retenu")
    }
    try validatePeople(read)
    let consolidation = KeywordConsolidator.consolidate(read.keywords)
    let assigned = consolidation.assigned
    let source: String
    switch (assigned.contains { $0.sources.contains(.image) }, assigned.contains { $0.sources.contains(.sidecar) }) {
    case (true, true): source = "both"
    case (true, false): source = "image"
    case (false, true): source = "sidecar"
    case (false, false): source = "none"
    }

    guard try Int.fetchOne(
        db, sql: "SELECT 1 FROM src_asset WHERE id = ?", arguments: [photoID]
    ) != nil else { return .photoNotFound }

    if let existing = try Double.fetchOne(
        db, sql: "SELECT read_at FROM src_meta WHERE asset_id = ?", arguments: [photoID]
    ), existing > read.readAt.timeIntervalSince1970 {
        return .stale
    }

    for table in ["src_meta", "src_sidecar", "src_keyword", "src_tag"] {
        try db.execute(sql: "DELETE FROM \(table) WHERE asset_id = ?", arguments: [photoID])
    }
    try db.execute(sql: """
        INSERT INTO src_meta (asset_id, image_size, image_mtime, image_status, source, anomalies, iptc_unread, read_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        """, arguments: [
            photoID, read.imageSize, read.imageMTime, read.imageStatus.rawValue,
            source, consolidation.anomalies, (read.imageStatus == .read && read.iptcNotRead) ? 1 : 0,
            read.readAt.timeIntervalSince1970,
        ])
    for sidecar in read.sidecars {
        try db.execute(sql: """
            INSERT INTO src_sidecar (asset_id, rel_path, naming, size, mtime, state)
            VALUES (?, ?, ?, ?, ?, ?)
            """, arguments: [
                photoID, PathNormalization.nfc(sidecar.relativePath), sidecar.naming.rawValue,
                sidecar.size, sidecar.mtime, sidecar.state.rawValue,
            ])
    }
    for keyword in read.keywords
    where !keyword.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        try db.execute(sql: """
            INSERT OR REPLACE INTO src_keyword (asset_id, container, field, ord, raw_value)
            VALUES (?, ?, ?, ?, ?)
            """, arguments: [
                photoID, keyword.container.rawValue, keyword.field.rawValue, keyword.ord, keyword.value,
            ])
    }
    for tag in consolidation.tags {
        try db.execute(sql: """
            INSERT INTO src_tag (asset_id, path_key, display_path, depth, assigned, in_image, in_sidecar)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            """, arguments: [
                photoID, tag.pathKey,
                tag.components.joined(separator: KeywordNormalization.componentSeparator),
                tag.depth, tag.assigned ? 1 : 0,
                tag.sources.contains(.image) ? 1 : 0, tag.sources.contains(.sidecar) ? 1 : 0,
            ])
    }
    // Les personnes sont rangées dans la même transaction (slice 006, FR-017).
    try writePeople(read, photoID: photoID, db: db)
    return .written
}
```

#### 2d. Indexeur : écrire par lots

Dans `Sources/CullingMedia/KeywordIndexer.swift`. La propriété `batchSize`, déclarée mais jamais lue aujourd'hui, prend son sens.
Un lot est rangé quand il est plein ou quand il a plus de 0,25 s, pour que l'interface reste à jour pendant une lecture lente. Une annulation range les photos déjà lues.

À ajouter dans `KeywordIndexer` :

```swift
/// Délai au-delà duquel un lot incomplet est rangé quand même, en secondes.
static let maximumWriteDelay: TimeInterval = 0.25
```

Fonctions à remplacer :

```swift
public init(catalog: Catalog, reader: KeywordMetadataReading = MetadataReader(), batchSize: Int = 50) {
    self.catalog = catalog
    self.reader = reader
    self.batchSize = max(1, batchSize)
}

public func run(
    library: Bibliotheque,
    root: URL,
    sidecarFiles: [SidecarFile],
    retryUnreadable: Bool = false,
    progress: @Sendable (Int, Int) -> Void
) async -> KeywordIndexOutcome {
    let photos: [Photo]
    let pending: [Photo]
    let observations: [Int64: [SidecarObservation]]
    do {
        photos = try catalog.photos(inLibrary: library.id)
        observations = SidecarMatcher.attach(photos: photos, sidecars: sidecarFiles)
        pending = try catalog.photosNeedingKeywordRead(
            inLibrary: library.id, sidecars: observations, retryUnreadable: retryUnreadable
        )
    } catch {
        return .catalogFailed(read: 0, message: String(describing: error))
    }

    var done = 0
    var failed = 0
    var notReread = 0
    // Photos lues, en attente de rangement : elles sont écrites par lots, en une transaction par lot.
    var waiting: [(read: PhotoKeywordRead, photoID: Int64)] = []
    var lastWrite = Date()

    /// Range les photos en attente. Renvoie le message d'un échec du catalogue, `nil` sinon.
    func writeWaiting() -> String? {
        guard !waiting.isEmpty else { return nil }
        let batch = catalog.writeKeywordReads(waiting)
        for (item, result) in zip(waiting, batch.results) where result == .written {
            // `.photoNotFound` et `.stale` ne comptent pas : rien n'a été rangé pour ces photos.
            done += 1
            if item.read.imageStatus == .unreadable || item.read.sidecars.contains(where: { $0.state == .unreadable }) { failed += 1 }
        }
        waiting.removeAll(keepingCapacity: true)
        lastWrite = Date()
        return batch.failure.map { String(describing: $0) }
    }

    progress(0, pending.count)
    for (index, photo) in pending.enumerated() {
        if Task.isCancelled {
            // Les photos déjà lues en entier sont rangées ; aucune n'est à moitié écrite.
            if let message = writeWaiting() { return .catalogFailed(read: done, message: message) }
            return .cancelled(read: done)
        }
        // Rien n'est écrit tant que la photo n'est pas lue en entier.
        guard let read = readPhoto(photo, root: root, observations: observations[photo.id] ?? []) else {
            // Le fichier a disparu depuis la découverte : la découverte suivante s'en charge.
            // Compté, pour que l'actualisation dise que ces photos n'ont pas été relues.
            notReread += 1
            progress(index + 1, pending.count)
            continue
        }
        if Task.isCancelled {
            if let message = writeWaiting() { return .catalogFailed(read: done, message: message) }
            return .cancelled(read: done)
        }
        waiting.append((read: read, photoID: photo.id))
        // Un lot plein, ou assez ancien pour que l'interface reste à jour pendant une lecture lente.
        if waiting.count >= batchSize || Date().timeIntervalSince(lastWrite) >= Self.maximumWriteDelay {
            if let message = writeWaiting() { return .catalogFailed(read: done, message: message) }
        }
        progress(index + 1, pending.count)
    }
    if let message = writeWaiting() { return .catalogFailed(read: done, message: message) }
    return .completed(read: done, failedPhotos: failed, notReread: notReread)
}
```

Ce que la validation ne couvre pas :

- aucun test nouveau n'a été écrit pour `writeKeywordReads`. Les tests existants l'exercent par `writeKeywordRead` (lot d'une photo) et par l'indexeur, dont un échec provoqué au milieu d'un lot ;
- le cas où SQLite annule toute la transaction (disque plein) est traité dans le code mais n'a pas été provoqué ;
- la taille de lot (50) est un choix prudent, pas un optimum mesuré.

### Changement 3 : ne plus faire grossir `AppModel`

C'est le changement le plus structurant et le seul qui ne soit pas mesuré : son gain est en lisibilité et en facilité de test, pas en secondes.
Je ne donne pas de code, parce qu'il s'agit de déplacer des propriétés et des fonctions existantes, pas d'en écrire.

Le principe est celui que le projet applique déjà à `ViewerController` et `CompareController` : un objet par fonctionnalité, qui possède son état publié et ses abonnements, et que `AppModel` crée et expose.
Les vues de la fonctionnalité observent ce petit objet au lieu du modèle entier.

Ordre proposé, une étape à la fois, chacune livrable seule :

1. **Rapprochement.** Sortir vers un `RelocationModel` les quelque 15 propriétés publiées et 25 fonctions de rapprochement (environ 270 lignes de `MediaHubCullingApp.swift`). C'est la partie la plus autonome : elle a ses propres vues (`RelocationSheet`, `RelocationProposalViews`) et ses propres tests.
2. **Collections et personnes**, sur le même principe, si l'étape 1 s'est bien passée.
3. **Observations.** Remplacer le gabarit répété 17 fois par une fonction générique du catalogue qui prend la requête et le rappel, et qui transmet les erreurs au lieu de les ignorer. Les 17 fonctions deviennent des appels d'une ligne.

Deux points demandent votre décision plutôt que la mienne :

- le plan de la slice 011 place la sélection multiple dans `AppModel` et note lui-même le risque « `MediaHubCullingApp.swift` qui grossit ». La loger dans son propre objet serait cohérent avec ce changement, mais ce serait un écart au plan écrit ;
- faire l'étape 1 avant ou après la slice 011. Après est plus sûr, puisque la slice 011 est en cours sur les mêmes fichiers.

À ne pas faire : introduire une architecture en couches (TCA, coordinateurs, cas d'usage) ou un nouveau framework. Le projet n'en a pas besoin.

## 6. Ce qui reste à mesurer

Dans l'ordre d'utilité :

1. Une vraie bibliothèque de 50 000 photos de bout en bout, sur le disque où elle vit : `docs/README.md` note que les mesures à grande échelle n'ont pas été faites.
2. Le coût d'ouvrir chaque fichier à chaque découverte (`ImageDecoder.isReadable`), surtout sur un disque externe. Si ce coût compte, la découverte peut réutiliser l'état connu quand la taille et la date d'un fichier n'ont pas changé.
3. La mémoire occupée par le cache de miniatures après un long défilement.
