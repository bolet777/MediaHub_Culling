# Contrat : Stockage sémantique

## Fichiers

1. Un fichier sémantique actif par catalogue ouvert, identifié par `catalog_instance_id`.
2. Chemin sous Application Support ; jamais à côté des photos.
3. Ouverture en lecture/écriture par l’application seule (même politique que le catalogue).

## Migrations

- `PRAGMA user_version` propre au fichier sémantique.
- Migration ascendante uniquement ; downgrade non supporté.
- Toute migration modifiant le sens des vecteurs exige un **nouveau** `VectorSpace.id` ou marquage `stale` global.

## Écritures atomiques

- Transaction SQLite pour mise à jour ligne + métadonnées de run.
- Fichier entier : écrire `*.tmp` puis `rename` si réécriture complète (rebuild).
- Après crash : au plus une transaction partielle rollback ; aucune ligne `valid` sans vecteur complet.

## Doublons

- Contrainte UNIQUE `(asset_id, vector_space_id)`.
- Insertion concurrente : UPSERT ou retry déterministe ; résultat final une seule ligne `valid` ou `inProgress`.

## Lecture

`servedEmbeddingRecord` (et `servedEmbedding`, qui en dérive le vecteur) lit **une seule fois** la ligne SQLite : vecteur FP16 et `SemanticSourceBinding` proviennent du même snapshot (pas de double lecture `servedEmbedding` + `storedEmbedding`).

Dans `AppModel.servedSemanticEmbedding` : I/O index hors `MainActor` ; au retour, le catalogue doit être le **même objet** avec le même `catalog_instance_id`, bibliothèque visible, espace actif et binding concordant avec la photo relue.

`servedEmbedding` retourne nil sauf si **toutes** les conditions suivantes sont vraies :

1. Fichier sémantique ouvert avec le `catalog_instance_id` du catalogue vivant (à l’ouverture).
2. Contexte `SemanticEmbeddingServeContext` : `vector_space_id` demandé = espace actif ; `Photo.libraryId` ∈ bibliothèques encore listées (non masquées).
3. `Photo.state == present` (fichier lisible côté catalogue).
4. Ligne `src_asset` présente pour cet `asset_id`.
5. `library_id` enregistré = `Photo.libraryId`.
6. `rel_path` enregistré = `Photo.relativePath` (NFC, sans barre initiale).
7. Empreinte taille/date enregistrée = celle dérivée de la photo catalogue.
8. État = `valid` et blob présent.

Un entier `asset_id` réutilisé pour une autre source (chemin, bibliothèque ou empreinte) **ne récupère jamais** l’ancien vecteur.

**Limite explicite** : remplacement au même chemin avec **même taille et même date** non détecté par cette empreinte.

**Hors invalidation** : regrouper ou séparer un couple DNG+JPEG (slice 039) ne change pas la source JPEG analysée tant que fichier, bibliothèque et chemin sont inchangés.

- Accès lot : `fetchPending(limit)` / `fetchByAssetIds([Int64])` pour tests et future recherche.

## Effacement

- `SemanticIndexErasure.erase(catalog:closing:)` (application) appelle `SemanticIndex.erase(for:closing:)` : vérifie `ai_meta.catalog_instance_id` sur disque, sessions via `SemanticIndexLiveCoordination` (registre d’encodage), handles ouverts (`SemanticIndexOpenHandleRegistry`) ; `shutDown()` ferme `DatabasePool` (GRDB) avant suppression ; refuse identité non prouvée, sessions actives ou handles non coordonnés ; en échec de fermeture, **aucun** fichier supprimé.
- Supprime le fichier `semantic-<instance>.sqlite` et ses journaux **sans** modifier `src_asset` ni fichiers photo.
- L’ancien fichier orphelin (mauvaise instance) peut rester jusqu’à nettoyage manuel ou politique de GC future (hors slice).

## mmap (optionnel)

- Si un fichier `.bin` contigu est ajouté, il doit être régénéré depuis SQLite ou tenu en sync ; corruption détectée par hash → rebuild.
- Aucune garantie documentée sur RSS sans mesure.