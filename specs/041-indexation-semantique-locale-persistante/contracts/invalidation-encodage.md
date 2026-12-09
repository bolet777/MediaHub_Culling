# Contrat : Invalidation et encodage en cours

## Identité immuable capturée (`SemanticEncodingCapture`)

Au **début** de l’encodage d’une photo, l’index enregistre et renvoie une capture figée :

| Champ | Contenu |
|---|---|
| `catalogInstanceID` | UUID du catalogue ouvert |
| `assetID` | `src_asset.id` |
| `binding` | `libraryId`, `rel_path` NFC, empreinte taille/date |
| `vectorSpaceID` | Espace vectoriel complet (version figée de la slice) |
| `encodingSequence` | Compteur monotone par `(asset_id, vector_space_id)` |
| `encodingEpoch` | Jeton `encoding_epoch` de l’espace vectoriel au démarrage |

La capture est l’identité **de la source au moment où l’encodage démarre**, pas une relecture après coup.

`markAllStale(vectorSpaceID)` : `valid` → `stale`, `inProgress` → `pending`, et **incrémente** `encoding_epoch` sur `ai_vector_space`. Tout commit avec un `encodingEpoch` obsolète est rejeté (`.spaceInvalidated`).

## Avant enregistrement (`commitValid`)

Dans **une transaction** SQLite, juste avant d’écrire `valid` :

1. `encodingSequence` en base = celui de la capture ; sinon **supersédé** (résultat ignoré, pas d’échec écrit).
2. Annulation demandée (`Task.isCancelled`) → **annulé** (pas de `valid`, pas d’échec qui écrase un succès récent).
3. Photo absente du catalogue → **photo retirée** ; vecteur `valid` antérieur au binding capturé → `stale` si la source a dérivé.
4. Photo présente mais `binding` actuel ≠ capture → **source changée** ; pas de `valid` avec le vecteur ; l’ancien `valid` incohérent → `stale`.
5. Espace vectoriel de la capture ≠ espace de la ligne → rejet.

Le vecteur enregistré utilise le **binding de la capture** (source effectivement encodée), jamais une photo relue dont le chemin a changé entre-temps.

## Résultats périmés

Un commit **supersédé**, **annulé**, **source changée** ou **photo retirée** :

- ne passe **pas** à `valid` ;
- n’appelle **pas** `failed` (un ancien échec ne remplace pas un succès récent) ;
- `storeFailed` retourne `false` et n’écrit rien si la ligne est déjà `valid` ;
- échec d’encodage : `commitFailed(capture:reason:)` lie l’échec à la séquence / epoch ; ne remplace pas un `valid` ni une tentative plus récente (`superseded`) ;
- ne modifie pas un `valid` plus récent.

## Invalidation persistante (`stale`)

- Avant d’enfiler une photo : si une ligne `valid` existe mais le binding catalogue a dérivé → `stale` (T020 / V-03).
- Changement d’espace vectoriel actif : `markAllStale` sur l’ancien espace (T022).
- Lecture : `stale` n’est jamais servi.

## Publication (T019, sans UI)

`SemanticIndexer.run` accepte un callback `publish(SemanticIndexingStatus)` :

- début de lot (`running`, total) ;
- passage à `encoding(assetID)` à chaque `beginEncoding` ;
- progression `completed` / `total` après chaque photo traitée.

## Limites (non garanties)

- Même chemin, même taille et même date après remplacement de fichier : **non détecté** par l’empreinte.
- Ces contrôles ne prétendent pas couvrir toute modification externe hors taille/date/chemin/bibliothèque.
- Regrouper / séparer un couple DNG+JPEG ne change pas la source JPEG analysée : pas d’invalidation du vecteur JPEG si binding inchangé.

## Reprise

Après rejet, une passe ultérieure peut encoder la **source actuelle** (idempotence si déjà `valid` et concordant ; sinon nouvel encodage sans boucle ni doublon de ligne).