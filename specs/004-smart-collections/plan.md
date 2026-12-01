# Implementation Plan: Collections intelligentes par mot-clé

**Branch**: `004-smart-collections` | **Date**: 2026-12-01 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification de `specs/004-smart-collections/spec.md`

**Statut** : plan prêt, **non implémenté**. Revue de l'utilisateur attendue.

## Summary

Enregistrer un filtre par mot-clé (slice 003) comme **collection intelligente** de la
bibliothèque affichée : une ligne de la barre latérale (nom, règle en clair, nombre), un clic
qui applique le filtre, un nombre qui suit l'indexation et l'actualisation, renommage,
suppression sans effet sur les photos ni les décisions, persistance au relancement.

Approche : **une table** `cull_collection` (migration `v4`), une règle JSON versionnée réduite
à un seul cas, **aucune photo stockée**, et un seul chemin de calcul : le contenu et le nombre
d'une collection sont ceux du **filtre existant**. Côté interface, une section de barre
latérale, une feuille de nom, un menu contextuel, une confirmation, et deux changements
d'étiquette dans la barre de filtre. Découpage en deux slices : voir `research.md`, section 1.

## Technical Context

**Language/Version**: Swift 5.9, paquet SwiftPM existant, macOS 14

**Primary Dependencies**: aucune nouvelle (GRDB, ImageIO déjà présents)

**Storage**: catalogue SQLite privé existant ; migration `v4-cull-collection`

**Testing**: XCTest, dossiers, catalogues et préférences temporaires ; fixtures de la slice 003

**Target Platform**: macOS 14+, application sandboxée

**Project Type**: application macOS native (SwiftUI + AppKit pour la grille)

**Performance Goals**: aucun seuil promis ; interface réactive, pas de travail lourd sur le thread
principal ; nombres en une seule observation

**Constraints**: ne rien écrire dans un dossier de photos ; ne toucher ni `cull_decision` ni `src_` ;
une seule table ajoutée ; aucune disposition cassée (taille minimale 640 pt, trois colonnes)

**Scale/Scope**: quelques collections par bibliothèque ; performances sur de grandes bibliothèques
**non mesurées**

**À vérifier au début du code** (aucun n'est une question à l'utilisateur) :
- T002 : feuille avec champ de texte, menu contextuel et `confirmationDialog` sous macOS 14 dans la
  hiérarchie existante (`NavigationSplitView`) : focus, garde du clavier de la grille, taille minimale.
- T003 : une observation unique des nombres ne republie que quand un nombre change.

## Constitution Check

| Principe | Verdict |
|---|---|
| I. Trier et retrouver avant l'analyse | Passe. « Retrouver Architecture » en un clic ; aucune IA. |
| II. Application native et autonome | Passe. Aucune dépendance ni intégration. |
| III. Originaux intacts et collections virtuelles | Passe. Une collection est une règle : ni copie, ni déplacement, aucune écriture de fichier (FR-016, test d'empreinte). |
| IV. Catalogue propre et données non confondues | Passe. Table `cull_` (choix de l'utilisateur), distincte des `src_` ; aucun `cull_decision` touché ; une seule table, sans colonne inutilisée sauf `manual` réservé (justifié, `data-model.md`). |
| V. Lectures externes et interface réactive | Passe. Rien d'externe ; lectures SQLite par observation hors du thread principal. |
| VI. Essais proportionnés sur données temporaires | Passe. Tests sur fixtures temporaires ; checklist manuelle courte sur dossier de démonstration préparé. |

Aucune violation à justifier. **Re-vérifié après la conception** : la feuille et la barre
latérale n'ajoutent aucune écriture de fichier ; la seule porte d'écriture est le catalogue.

Complexité réelle à surveiller :
- le **filtre est partagé** entre vue filtrée et vue collection : le risque est un état incohérent
  (collection active alors que le filtre a changé) ;
- la **disposition** de la barre latérale (régression de la slice 003) ;
- la **course** entre observation des nombres et écriture de la lecture (nombres provisoires).

## Project Structure

### Documentation (cette slice)

```text
specs/004-smart-collections/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── contracts/
│   ├── collections-barre-laterale.md
│   └── regle-collection.md
├── quickstart.md
├── tasks.md
├── analysis.md
└── checklists/requirements.md
```

### Source Code (prévu)

```text
Sources/CullingCore/
├── Catalog.swift                  (modifié : migration v4 seulement ; v1 à v3 intactes)
├── Collection.swift               (nouveau : PhotoCollection, CollectionRule, CollectionName)
└── CatalogCollections.swift       (nouveau : créer, renommer, supprimer, lister, observer avec nombres)

Sources/MediaHubCulling/
├── MediaHubCullingApp.swift       (modifié : état et actions du modèle ; filtre partagé)
├── LibraryWindow.swift            (modifié : section de la barre latérale)
├── KeywordFilterBar.swift         (modifié : étiquette « Collection : », boutons)
└── CollectionSidebar.swift        (nouveau : section, lignes, feuille de nom, confirmation, textes)

Scripts/demo-library.sh            (nouveau, mince : prépare un dossier de démonstration neuf)

Tests/CullingCoreTests/CollectionCatalogTests.swift
Tests/MediaHubCullingTests/CollectionModelTests.swift
Tests/MediaHubCullingTests/CollectionLayoutTests.swift
Tests/MediaHubCullingTests/KeywordGridTests.swift          (étendu : collection = filtre)
Tests/CullingCoreTests/RelaunchTests.swift                 (modifié : liste des tables)
Tests/README.md
```

**Structure Decision** : on étend les cibles existantes (`CullingCore`, `MediaHubCulling`). Aucune
nouvelle cible. Le type s'appelle `PhotoCollection`, pas `Collection`, pour ne pas masquer le
protocole de la bibliothèque standard.

## Conception

### Catalogue (`CullingCore`)

- Migration `v4-cull-collection` (table, contrainte d'unicité, index). Aucune autre modification de
  schéma, aucune modification de `v1` à `v3`, de `upsertPhotos`, `removePhotos`, `setDecision`.
- `CollectionName` : normalisation (retrait des espaces de bord, NFC), clé (NFC en minuscules), validation
  (1 à 80). Pure.
- `CollectionRule` : encodage canonique et reconnaissance de la version 1 (`contracts/regle-collection.md`),
  pure ; produit `pathKey` et composants.
- `PhotoCollection` : `id`, `libraryID`, `name`, `kind`, `rule` (reconnue ou non), `createdAt`.
- API : `createSmartCollection(libraryID:name:components:) throws -> PhotoCollection`,
  `renameCollection(id:to:)`, `deleteCollection(id:)`, `collections(inLibrary:)`,
  `observeCollections(inLibrary:onChange:)` qui publie, **dans une seule observation**, la liste et le
  nombre de chaque collection reconnue (`COUNT` de la requête du filtre). Erreurs typées : nom pris, nom
  invalide, introuvable.
- `removeDuplicates` sur la liste et les nombres.

### Modèle (`AppModel`)

- État : `collections: [CollectionRow]` (collection, nombre, provisoire), `activeCollectionID: Int64?`,
  `collectionDraft` (feuille : création ou renommage, message), `pendingCollectionDeletion`.
- `canSaveCollection` : filtre actif et `activeCollectionID == nil`.
- *(Livré sous une autre forme, relecture T029 : `beginSavingCollection()`, `beginRenamingCollection(id:)`, `setCollectionDraftName(_:)`, `submitCollectionDraft()`, `cancelCollectionDraft()`, `requestCollectionDeletion(id:)`, `confirmCollectionDeletion()`, `cancelCollectionDeletion()` : la feuille et la confirmation sont des états du modèle, testables sans interface.)*
- `createCollectionFromFilter(name:)`, `selectCollection(id:)`, `leaveCollection()`,
  `renameCollection(id:to:)`, `deleteCollection(id:)` (après confirmation).
- `selectCollection` **appelle** `applyKeywordFilter` (même code, même observation), puis pose
  `activeCollectionID`. `applyKeywordFilter` appelé ailleurs, `clearKeywordFilter` et le changement
  de bibliothèque effacent `activeCollectionID`. `leaveCollection` est un chemin dédié (cliquer la
  bibliothèque déjà affichée est aujourd'hui sans effet).
- Les nombres sont provisoires quand `discovery` ou `keywordIndexing` est en cours.
- Observation des collections démarrée et arrêtée avec la bibliothèque (comme les autres
  abonnements) ; réinitialisée au changement de bibliothèque.
- Erreurs : bannière non modale existante (`keywordError`), rien de fait à moitié.

### Interface (`MediaHubCulling`)

- `CollectionSidebar.swift` : section et lignes, `lineLimit(1)`, aucun `fixedSize` vertical ;
  `contextMenu` (Renommer…, Supprimer…) et actions d'accessibilité ; feuille de nom
  (`.sheet`), `confirmationDialog` ; textes purs (`CollectionText`) testables sans fenêtre.
- `KeywordFilterBar.swift` : « Collection : … · n photos sur N » et « Quitter la collection » quand une
  collection est active ; « Enregistrer comme collection… » quand `canSaveCollection`.
- `LibraryWindow.swift` : la section sous les bibliothèques ; clic sur la bibliothèque affichée =
  `leaveCollection()`.
- Clavier : feuille ouverte = lettres en texte (garde de la slice 002) ; clavier rendu à la grille
  après chaque commande qui ne laisse pas de feuille.

### Données de démonstration

`Scripts/demo-library.sh [dossier]` : crée le dossier de démonstration (par défaut
`/tmp/culling-demo-collections`, **sous `/tmp` ou `$TMPDIR` seulement**), appelle l'export de fixtures
existant, affiche le chemin ; `--refresh [dossier]` appelle la modification existante. Il refuse un
dossier non vide, un lien symbolique et tout dossier hors temporaire, ne connaît aucune
bibliothèque réelle, n'écrit que dans ce dossier et ne supprime rien. *(Livré ainsi ; le plan
initial parlait de `mktemp -d` et de `--mutate`.)*

## Matrice de tests (tout est temporaire)

| Risque | Test | Suite |
|---|---|---|
| Migration cassant l'existant | une seule table ajoutée ; SQL de `v1` à `v3` identique ; migration idempotente | `CollectionCatalogTests`, `RelaunchTests` |
| Nom : doublon, casse, Unicode, vide, long | refus sans rien écrire ; casse de son propre nom permise ; course : l'index unique tranche | `CollectionCatalogTests` |
| Règle non reconnue perdue ou évaluée | conservée octet pour octet, sans nombre, renommable, supprimable | `CollectionCatalogTests`, `CollectionModelTests` |
| Compteur différent du filtre | nombre == `photoIDs.count` pour chaque mot-clé des fixtures ; descendants | `CollectionCatalogTests` |
| Suppression qui touche autre chose | `cull_decision`, `src_asset`, tables de mots-clés identiques à l'octet près ; photos présentes ; dossier identique | `CollectionCatalogTests`, `CollectionModelTests` |
| Collection ≠ filtre | mêmes photos, même ordre, même nombre ; grille réelle | `CollectionModelTests`, `KeywordGridTests` |
| État incohérent (collection active, filtre changé) | autre mot-clé, retrait, bibliothèque, suppression : `activeCollectionID` effacé, collection inchangée | `CollectionModelTests` |
| Persistance | nouveau modèle sur le même catalogue : mêmes collections ; 0 fichier relu | `CollectionModelTests` |
| Suivi des fichiers | `mutateForRefresh` puis actualisation : 8 → 7 ; ajout : entre ; 0 : reste | `CollectionModelTests` |
| Nombre présenté comme définitif pendant la lecture | indexeur scripté suspendu : nombre provisoire, puis définitif | `CollectionModelTests` |
| Échec du catalogue | déclencheur SQLite réversible : message non modal, rien de fait à moitié, grille et décisions inchangées | `CollectionModelTests` |
| Disposition cassée | vraie `LibraryWindow` : taille minimale 640, trois colonnes, grille qui défile, avec section garnie, noms et règles très longs, feuille ouverte | `CollectionLayoutTests` |
| Clavier volé par la feuille | lettres = texte pendant la feuille ; raccourcis rendus après | `CollectionModelTests`, `KeywordGridTests` |
| Fichier écrit | empreinte du dossier avant et après créer, renommer, supprimer, actualiser | `CollectionModelTests` |

**Ce que les tests ne prouvent pas** (reste à l'essai de l'utilisateur ou non vérifié) : le rendu
de la section, de la feuille et du menu contextuel ; le vrai clic droit ; VoiceOver ; les performances
sur de grandes bibliothèques ; le comportement réel de la feuille sous macOS (à confirmer à T002 par un
essai hors écran, puis par l'utilisateur).

## Ordre de réalisation

1. Vérifications d'interface et d'observation (T002, T003).
2. Catalogue : tests, types purs, migration, API (T004 à T007).
3. Story 1 : modèle, barre latérale, feuille, barre de filtre (T008 à T015).
4. Story 2 : suivi des fichiers, nombres provisoires, états vides (T016 à T018).
5. Story 3 : renommer, supprimer (T019 à T021).
6. Clôture : script de démonstration, README des tests, passe complète, copie isolée, vérification,
   courte checklist manuelle de l'utilisateur, statuts, commit local (T022 à T030).

## Complexity Tracking

| Écart | Pourquoi | Alternative écartée |
|---|---|---|
| `kind` accepte `manual` sans le produire | SQLite ne sait pas élargir un `CHECK` ; évite de reconstruire la table à la slice suivante | contrainte réduite à `smart` puis reconstruction de la table |
| Un script de démonstration | évite à l'utilisateur la variable d'environnement et le `swift test --filter` ; il appelle les exports existants | aucune préparation automatique (procédure longue, contraire à la demande) |
