# Implementation Plan: Collections manuelles

**Branch**: `005-manual-collections` | **Date**: 2026-12-01 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification de `specs/005-manual-collections/spec.md`

**Statut** : plan réalisé ; slice close le 2026-12-01 (voir `verification.md`).

## Summary

Permettre de **ranger des photos à la main** dans des collections nommées de la bibliothèque :
une section « COLLECTIONS » de la barre latérale, une commande « Ajouter à une collection… » et
un bloc « Collections » dans le panneau de la photo sélectionnée, l'affichage d'une collection dans
la grille, le retrait d'une photo, le renommage et la suppression d'une collection, la persistance, et
un comportement **sûr** quand une photo rangée disparaît.

Approche : **une table** `cull_member` (migration `v5`), qui lie l'identifiant interne d'une photo à
une collection (`cull_collection`, `kind = 'manual'`, déjà prévue en 004), **sans** clé étrangère sur la
photo (comme les décisions) : un identifiant supprimé n'est jamais réutilisé, donc un fichier recréé
n'hérite d'aucune appartenance (aucun rapprochement automatique) ; un fichier remplacé **sur place** garde
son identité et ses appartenances (limite déclarée) ; les membres disparus sont signalés et oubliables. **Aucune refonte d'identité** (`research.md`, section 2).
Une seule requête donne le contenu de la grille **et** le nombre. Côté interface : le bloc de la photo,
une section de barre latérale, la feuille de nom et la confirmation de la 004 réutilisées, un état
d'affichage exclusif avec le filtre et les collections intelligentes.

## Technical Context

**Language/Version**: Swift 5.9, paquet SwiftPM existant, macOS 14

**Primary Dependencies**: aucune nouvelle (GRDB, ImageIO déjà présents)

**Storage**: catalogue SQLite privé existant ; migration `v5-cull-member`

**Testing**: XCTest, dossiers, catalogues et préférences temporaires ; fixtures de la slice 003 (29 photos)

**Target Platform**: macOS 14+, application sandboxée

**Project Type**: application macOS native (SwiftUI + AppKit pour la grille)

**Performance Goals**: aucun seuil promis ; interface réactive ; une seule observation pour la section de la
barre latérale, une pour la collection affichée, une pour le bloc de la photo

**Constraints**: ne rien écrire dans un dossier de photos ; ne toucher ni `cull_decision` ni `src_` ; une
seule table ajoutée ; aucune disposition cassée (taille minimale 640 pt, trois colonnes) ; aucune
refonte d'identité

**Scale/Scope**: quelques dizaines de collections par bibliothèque ; performances sur de grandes
bibliothèques ou de grandes collections **non mesurées**

**À vérifier au début du code** (aucun n'est une question à l'utilisateur) :
- T002 : un `Menu` SwiftUI dans le panneau de droite (liste, entrée cochée inactive, « Nouvelle
  collection… ») ne vole pas le clavier de la grille et ne change pas la taille minimale ; sinon
  alternative documentée (`research.md`, section 4).
- T003 : `foreignKeysEnabled` rend la cascade de `cull_member` effective ; une observation unique publie
  seulement quand la liste, un nombre ou un nombre d'introuvables change.
- T004 : le piège de `clearKeywordFilter()` (retour anticipé sans filtre) avec une collection manuelle active.

## Constitution Check

| Principe | Verdict |
|---|---|
| I. Trier et retrouver avant l'analyse | Passe. Ranger et retrouver à la main ; aucune IA. |
| II. Application native et autonome | Passe. Aucune dépendance ni intégration. |
| III. Originaux intacts et collections virtuelles | Passe. Une collection est une liste d'identifiants dans le catalogue : ni copie, ni déplacement, aucune écriture de fichier (FR-016, test d'empreinte). Retirer ou supprimer ne supprime aucune photo. |
| IV. Catalogue propre et données non confondues | Passe. Table `cull_` (choix de l'utilisateur), distincte des `src_` ; aucune table existante modifiée ; aucun `cull_decision` touché ; pas de `position` (inutilisée) ; `rel_path` copié justifié (nommer un introuvable, `data-model.md`). Les appartenances ne se mêlent ni aux décisions ni aux mots-clés. |
| V. Lectures externes et interface réactive | Passe. Rien d'externe ; lectures SQLite par observation hors du thread principal ; le nombre ne dépend d'aucune lecture de fichier. |
| VI. Essais proportionnés sur données temporaires | Passe. Tests sur fixtures temporaires, `TemporaryLibrary` ; checklist manuelle courte sur dossier de démonstration préparé. |

Aucune violation à justifier. **Identité** : la constitution (« Identité » dans `docs/02-architecture.md`) prévoit une
identité durable à plus tard ; cette slice **ne la contourne pas** et **ne la présente pas comme résolue** :
elle déclare ses limites (`research.md`, sections 2 et 10). **Re-vérifié après la conception** : la seule
porte d'écriture est le catalogue ; aucune écriture n'est déclenchée par une découverte.

Complexité réelle à surveiller :
- la **vue exclusive** : trois portées (bibliothèque, filtre, collection manuelle) dans une seule
  recomputation de la grille, avec `activeCollectionID` partagé avec la 004 : le risque est un état incohérent
  (membres affichés alors qu'un filtre est actif, ou l'inverse) ;
- la **sélection au retrait** : une règle nouvelle (voisine) à côté de la règle « vidée » de la 003 ;
- le **clavier** : un `Menu` dans le panneau de droite et deux feuilles (nom, confirmation d'oubli) ;
- la **disposition** du bloc (photo dans 41 collections) et du message d'introuvables (régression de la 003) ;
- les **introuvables** : ne jamais les compter ni les masquer, ne jamais les rattacher.

## Project Structure

### Documentation (cette slice)

```text
specs/005-manual-collections/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── contracts/
│   ├── collections-manuelles.md
│   └── appartenance-et-identite.md
├── quickstart.md
├── tasks.md
├── analysis.md
└── checklists/requirements.md
```

### Source Code (prévu)

```text
Sources/CullingCore/
├── Catalog.swift                  (modifié : migration v5 seulement ; v1 à v4 intactes)
├── Collection.swift               (modifié : types d'appartenance, résultats, erreurs ; CollectionName inchangé)
├── CatalogCollections.swift       (modifié : kind explicite dans les lectures ; renommer/supprimer inchangés)
└── CatalogMembers.swift           (nouveau : migration v5 (table), ajouter, retirer, oublier, requêtes, observations)

Sources/MediaHubCulling/
├── MediaHubCullingApp.swift       (modifié : état et actions du modèle ; portée de la grille)
├── LibraryWindow.swift            (modifié : section « COLLECTIONS », feuille de nom partagée, confirmations)
├── CollectionSidebar.swift        (modifié : mode de création manuelle de la feuille, textes)
├── ManualCollectionSection.swift  (nouveau : section, lignes, bouton +, libellés d'accessibilité)
├── CollectionMembershipPanel.swift(nouveau : bloc « Collections » de la photo, menu d'ajout)
├── PhotoPreview.swift             (modifié : insertion du bloc entre décision et mots-clés)
└── KeywordFilterBar.swift         (modifié : barre de la collection manuelle, message d'introuvables)

Scripts/demo-library.sh            (modifié : option --vanish)

Tests/CullingCoreTests/ManualCollectionCatalogTests.swift
Tests/CullingCoreTests/RelaunchTests.swift                  (modifié : liste des tables)
Tests/MediaHubCullingTests/ManualCollectionModelTests.swift
Tests/MediaHubCullingTests/ManualCollectionGridTests.swift
Tests/MediaHubCullingTests/ManualCollectionLayoutTests.swift
Tests/Support/KeywordFixtures.swift                          (modifié : `vanishForMembership`, fixtures supprimées/renommées/réécrites)
Tests/CullingMediaTests/KeywordFixtureExportTests.swift      (modifié : test sauté sans CULLING_VANISH_FIXTURES)
Tests/README.md
```

**Structure Decision** : on étend les cibles existantes. Aucune nouvelle cible. Le bloc de la photo et la
section de la barre latérale sont de nouveaux fichiers pour ne pas allonger `PhotoPreview` ni
`CollectionSidebar`.

## Conception

### Catalogue (`CullingCore`)

- Migration `v5-cull-member` (`data-model.md`) : table, clé primaire, clé étrangère en cascade, index. **Aucune**
  modification de `v1` à `v4`, `upsertPhotos`, `removePhotos`, `setDecision`, `renameCollection`,
  `deleteCollection`.
- Types : `MemberAddResult` (`added` | `alreadyMember`), `MemberRemoveResult` (`removed` | `notAMember`),
  `ManualCollectionSummary` (collection, `presentCount`, `missingCount`), `MissingMember` (chemin copié) ;
  `CollectionError` étendu : `notManual`, `photoNotFound`, `photoInOtherLibrary`.
- API (une transaction chacune ; contrat : `contracts/appartenance-et-identite.md`, section 5) :
  `createManualCollection(libraryID:name:addingPhotoID:)`, `addPhoto(_:toCollection:)`,
  `removePhoto(_:fromCollection:)`, `forgetMissingMembers(inCollection:)`, `photoIDs(inCollection:)`,
  `missingMembers(inCollection:)`, `manualCollectionSummaries(inLibrary:)`,
  `observeManualCollections(inLibrary:onChange:)`, `observeMemberPhotoIDs(inCollection:onChange:)`,
  `observeCollectionIDs(containingPhoto:inLibrary:onChange:)`.
- **Une seule requête** de contenu (`memberPhotoIDsSQL`) : `cull_member` ⨝ `src_asset` (`root_id = library_id`),
  ordre `rel_path` casse ignorée ; `COUNT` de cette requête = le nombre ; les introuvables = membres sans
  ligne `src_asset`. Même style que `photoIDsSQL` (004).
- Les lectures existantes (`fetchCollections`) gardent `kind = 'smart'` ; une lecture manuelle distincte est ajoutée.
- `removeDuplicates` sur les trois observations.
- Aucun appel à `removePhotos` ni à `upsertPhotos` n'écrit une appartenance ; `removePhotos` n'est **pas** modifiée
  pour les nettoyer (principe 5 du contrat).

### Modèle (`AppModel`)

- État :
  - `manualCollections: [ManualCollectionSummary]` (observation, démarrée et arrêtée avec la bibliothèque) ;
  - `activeCollectionID: Int64?` (**commun** avec la 004 : un seul identifiant, les identifiants viennent de la
    même table) ;
  - `memberPhotoIDs: Set<Int64>?` : **non nil seulement quand la collection active est manuelle** ; c'est
    la portée de la grille. Invariant : `memberPhotoIDs != nil ⇒ keywordFilter == nil` et
    `activeCollectionID` est manuelle ;
  - `membershipCollectionIDs: Set<Int64>` (collections de la photo sélectionnée, observation par photo) ;
  - `collectionDraft` : `Mode` étendu : `.createManual(libraryID:, addingPhotoID: Int64?)` ;
  - `pendingMissingForget: Int64?` (confirmation « Oublier ») ;
  - `pendingCollectionDeletion` (existant) sert aux deux types.
- `recomputeDisplayedPhotos` généralisé : **portée** = filtre si `keywordFilter != nil`, sinon membres si
  `memberPhotoIDs != nil`, sinon bibliothèque. La règle de la 003 (sélection vidée si hors grille) reste le
  défaut.
- Exclusivité : `applyFilter` (existant) **efface** la portée de membres et son abonnement ; `selectManualCollection(id:)`
  **efface** le filtre (sans recomputation intermédiaire visible), pose `memberPhotoIDs`, `activeCollectionID`,
  démarre l'observation `observeMemberPhotoIDs`. `clearKeywordFilter()` : **piège** (retour anticipé sans
  filtre) : refactorer en `leaveActiveScope()` qui efface filtre, membres et `activeCollectionID`, puis
  recompute une seule fois ; `clearKeywordFilter()` et `leaveCollection()` l'appellent. Le changement de
  bibliothèque réinitialise tout (`resetCollectionState`).
- Actions : `beginCreatingManualCollection(addingSelectedPhoto:)`, `addSelectedPhoto(toCollection:)`,
  `removeSelectedPhoto(fromCollection:)`, `removeSelectedPhotoFromActiveCollection()`,
  `selectManualCollection(id:)`, `requestForgetMissingMembers()`, `confirmForgetMissingMembers()`,
  `cancelForgetMissingMembers()`, `submitCollectionDraft()` (étendu) ; renommer et supprimer passent par les
  fonctions existantes (par identifiant).
- Capture : l'identifiant de la photo est capturé **au moment de l'appel** (comme `decide`), avant toute
  écriture ; la feuille capture la photo à l'ouverture.
- **Retrait de la photo courante d'une collection affichée** : avant l'écriture, calculer la voisine
  (`displayedPhotos` : suivante, sinon précédente, sinon nil) ; après l'écriture **réussie** et la
  recomputation, `selectedPhotoID = voisine` ; échec : rien ne bouge. N'agit **jamais** sur `decisions`.
- Observations par photo : `membershipCollectionIDs` suit `selectedPhotoID` (démarrée à la sélection, annulée
  au changement, comme l'observation des mots-clés d'une photo) ; garde de fraîcheur par identifiant.
- Erreurs : bannière non modale existante (`keywordError`) ; rien de fait à moitié.
- Clavier : `requestGridFocus()` après chaque commande qui ne laisse pas de feuille ni de confirmation ;
  `DecisionShortcut` refuse déjà avec une feuille attachée (garde 002/004) : la confirmation « Oublier »
  suit la même garde (test).

### Interface (`MediaHubCulling`)

- `ManualCollectionSection.swift` : titre « COLLECTIONS » + bouton « + », lignes (`lineLimit(1)`, aucun
  `fixedSize` vertical), marqueur d'introuvables, ligne d'aide, libellés d'accessibilité, `contextMenu`
  (Renommer…, Supprimer…) et actions d'accessibilité ; textes purs (`ManualCollectionText`) testables sans fenêtre.
- `CollectionMembershipPanel.swift` : bloc « Collections » (lignes + croix, « Dans aucune collection. »,
  `Menu` « Ajouter à une collection… » : entrées cochées inactives, « Nouvelle collection… »).
- `PhotoPreview.swift` : le bloc entre `DecisionPanel` (ligne 88) et `KeywordPanel` (ligne 91).
- `KeywordFilterBar.swift` : barre « Collection : nom · n photos sur N », « Quitter la collection »,
  « Retirer de la collection » ; message d'introuvables (avec « Oublier »).
- `CollectionSidebar.swift` : la feuille de nom gagne le mode manuel (titre, pas de règle, pas de nom proposé).
- `LibraryWindow.swift` : la section au-dessus des collections intelligentes ; confirmations « Supprimer »
  (texte adapté au type) et « Oublier ».

### Données de démonstration

`Scripts/demo-library.sh` (existant) : **la même commande** prépare le dossier. Option facultative
`--vanish [dossier]` : applique **une seule fois** à un dossier de démonstration intact (même
vérifications que `--refresh`) trois changements d'un « autre outil » : une photo **supprimée**, une
**renommée**, une **réécrite en place** (via `KeywordFixtures.vanishForMembership`, test sauté sans
`CULLING_VANISH_FIXTURES`). Les garde-fous existent (dossier temporaire seulement, pas de lien symbolique, pas
de bibliothèque réelle). **Écart assumé** : le commentaire du script dit « ne supprime rien » ; avec
`--vanish`, il supprime et renomme trois fixtures **nommées** du dossier de démonstration (`research.md`,
section 12). Ce script n'est **pas** écrit à cette étape (documents seulement).

## Matrice de tests (tout est temporaire)

| Risque | Test | Suite |
|---|---|---|
| Migration cassant l'existant | une seule table ajoutée ; SQL de `v1` à `v4` identique ; migration idempotente ; cascade active | `ManualCollectionCatalogTests`, `RelaunchTests` |
| Doublon | deux ajouts : un membre ; date et `rel_path` d'origine conservés ; ajouts concurrents | `ManualCollectionCatalogTests` |
| Plusieurs collections | une photo dans trois collections ; retrait d'une seule | `ManualCollectionCatalogTests` |
| Autre bibliothèque | ajout refusé, rien écrit ; liste et menu sans les collections de l'autre | `ManualCollectionCatalogTests`, `ManualCollectionModelTests` |
| Collection intelligente | ajout refusé (`notManual`) ; jamais de membre ; listes séparées | `ManualCollectionCatalogTests` |
| Suppression qui touche autre chose | `cull_decision`, `src_asset`, tables de mots-clés identiques à l'octet près ; membres des autres collections intacts | `ManualCollectionCatalogTests`, `ManualCollectionModelTests` |
| Retrait qui touche autre chose | idem ; décision, mots-clés, fichier identiques | idem |
| **Photo disparue** (I3) | `removePhotos` : membre introuvable conservé, non compté, `rel_path` lisible | `ManualCollectionCatalogTests` |
| **Fichier recréé** (I4) | `upsertPhotos` après `removePhotos` : nouvel `asset_id`, absent de toute collection, ancien introuvable | `ManualCollectionCatalogTests` |
| **Renommé** (I5) | ancien introuvable, nouveau hors collection, aucun rapprochement | `ManualCollectionCatalogTests` (vraie découverte) |
| **Réécrit en place** (I2) | même `asset_id`, reste membre | `ManualCollectionCatalogTests` |
| **Dossier inaccessible** (I6) | photos `unavailable` : membres comptés, aucun introuvable | `ManualCollectionCatalogTests`, `ManualCollectionModelTests` |
| Découverte incomplète (I9) | aucun membre devenu introuvable | `ManualCollectionCatalogTests` |
| Oublier | seuls les introuvables de la collection ; membres présents et autres collections intacts | `ManualCollectionCatalogTests`, `ManualCollectionModelTests` |
| Nombre ≠ grille | nombre == `photoIDs(inCollection:).count` après chaque opération ; ordre de la bibliothèque | `ManualCollectionCatalogTests`, `ManualCollectionGridTests` |
| Persistance | nouveau modèle sur le même catalogue : mêmes collections, membres, nombres ; 0 fichier relu | `ManualCollectionModelTests` |
| État incohérent (filtre et membres) | tous les passages entre bibliothèque, filtre, collection intelligente, collection manuelle : un seul état ; invariant `memberPhotoIDs` | `ManualCollectionModelTests` |
| Quitter ne recalcule pas (piège) | quitter une manuelle (aucun filtre) rend toute la bibliothèque | `ManualCollectionModelTests` |
| Sélection au retrait | voisine suivante, sinon précédente, sinon aucune ; aperçu suit ; clavier rendu ; autre vue : sélection inchangée ; aucune décision écrite ; avance non appliquée | `ManualCollectionModelTests`, `ManualCollectionGridTests` |
| Photo qui sort sans geste | sélection vidée sans autre choix (règle 003) | `ManualCollectionModelTests` |
| Création et ajout | atomique : échec (photo disparue, déclencheur SQLite) ne laisse aucune collection vide ; nom refusé : feuille ouverte | `ManualCollectionCatalogTests`, `ManualCollectionModelTests` |
| Échec du catalogue | déclencheur SQLite réversible : message non modal, rien de fait à moitié, grille et décisions inchangées | `ManualCollectionModelTests` |
| Disposition cassée | vraie `LibraryWindow` : taille minimale 640, trois colonnes, grille qui défile, 41 collections, photo dans 41 collections, noms très longs, menu/feuille/confirmation ouverts, message d'introuvables | `ManualCollectionLayoutTests` |
| Clavier volé | lettres = texte pendant la feuille et la confirmation ; raccourcis rendus après toute commande | `ManualCollectionModelTests`, `ManualCollectionGridTests` |
| Décisions préservées | décision et pastille identiques après ajout, retrait, suppression, oubli ; avance sur la grille de la collection | `ManualCollectionModelTests`, `ManualCollectionGridTests` |
| Fichier écrit | empreinte du dossier avant et après toutes les commandes | `ManualCollectionModelTests` |
| Fixtures du script | `vanishForMembership` : trois changements sur le dossier attendu, refus d'un autre dossier | `KeywordFixtureExportTests` |

**Ce que les tests ne prouvent pas** (reste à l'essai de l'utilisateur ou non vérifié) : le rendu du
bloc, de la section, du `Menu`, de la feuille et du message ; le vrai clic droit ; VoiceOver ; le focus après un vrai
choix dans le `Menu` ; les performances sur de grandes collections ; un vrai outil qui déplace ou
renomme des fichiers **pendant** une actualisation ; l'identité durable (elle n'existe pas : les tests décrivent
la limite actuelle).

## Ordre de réalisation

1. Vérifications d'interface, de cascade et de portée (T002 à T004).
2. Catalogue : tests, types, migration, API (T005 à T009).
3. Story 1 : modèle, section, bloc, feuille, barre, vue exclusive (T010 à T019).
4. Story 2 : retrait, sélection voisine, plusieurs collections (T020 à T023).
5. Story 3 : renommer, supprimer (T024 à T026).
6. Story 4 : introuvables, oublier, fixtures et script `--vanish` (T027 à T032).
7. Clôture : README des tests, passe complète, copie isolée, vérification, courte checklist manuelle de
   l'utilisateur, statuts, commit local (T033 à T038).

## Complexity Tracking

| Écart | Pourquoi | Alternative écartée |
|---|---|---|
| Une copie de contexte `rel_path` dans `cull_member` | seul moyen de nommer un membre introuvable (la ligne `src_asset` n'existe plus) ; même précédent que `cull_decision` | n'afficher qu'un nombre : l'utilisateur ne saurait pas **quoi** a disparu |
| `activeCollectionID` partagé entre intelligentes et manuelles | un seul état de vue, un seul identifiant (même table) ; moins d'états à garder cohérents | deux variables parallèles (incohérences possibles) |
| `memberPhotoIDs` optionnel comme portée de grille | distingue « aucune portée » de « collection vide » sans second booléen | un booléen `isManualScope` séparé |
| `--vanish` dans le script de démonstration | l'essai de la story 4 est impossible sans modifier le dossier ; une seule commande de plus, mêmes garde-fous | procédure manuelle de suppression et de renommage : longue, risque d'erreur sur un vrai dossier |
