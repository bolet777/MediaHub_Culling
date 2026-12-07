# Contrat : persistance et fichiers

## Enregistrement

Une association est une ligne `AssociationCulling`. La clé `(asset_id, path_key)` interdit le doublon. `added_at` ne bouge pas si la ligne existe déjà.

Créer et associer sont la même transaction. Associer un mot-clé déjà connu est la même transaction pour toutes les photos de `CibleAjout.photoIDs` encore présentes. Un échec annule toute l’opération.

La migration est `v18-cull-keyword`. Elle ajoute `cull_keyword` et rien d’autre. Son identifiant se trie avant `v9-src-root-hidden`, comme les migrations `v10` à `v17`.

## Ce qu’une relecture a le droit de changer

`storeKeywordRead` continue de remplacer `src_meta`, `src_sidecar`, `src_keyword` et `src_tag` de la photo, et les personnes et la note de fichier déjà rangées avec eux. Il ne supprime pas `cull_keyword`. Une lecture plus ancienne qui est ignorée aujourd’hui le reste.

`clearKeywordIndex` continue d’effacer l’index de lecture de la bibliothèque. Il n’efface pas `cull_keyword`.

Une photo retirée de `src_asset` perd ses associations par la cascade. Les décisions ne sont pas modifiées par ces opérations.

## Réunion pour l’affichage, la liste et le filtre

L’affichage d’une photo réunit `src_tag` assigné et `cull_keyword` par `path_key`. Sans ligne `cull_keyword`, le résultat d’une photo reste celui d’aujourd’hui.

La liste de la bibliothèque compte une photo une seule fois pour un `path_key`, qu’elle le porte par le fichier, par une association, ou par les deux. Un mot-clé seulement local apparaît dans cette liste.

Le filtre, et donc une collection intelligente qui l’utilise, retient une photo si :

- un `src_tag` de la photo a ce `path_key`, ou
- un `cull_keyword` de la photo a ce `path_key`, ou un `path_key` qui commence par cette clé suivie de U+001F.

Les identifiants sont uniques. L’ordre reste celui de la grille. Les combinaisons de filtres déjà livrées ne changent pas de règle : le mot-clé est simplement vrai pour ces photos en plus.

Un mot-clé seulement lu, sans association locale, disparaît si la relecture ne le trouve plus. Un mot-clé associé localement reste, même si la relecture ne le trouve plus dans le fichier. Sa provenance affichée ne dit plus le fichier.

## Fichiers et autorisations

L’association locale ne lit pas le signet et ne modifie ni `notes_write_enabled` ni `decisions_write_enabled`. Sans accord de mots-clés, ou si le fichier est refusé, aucun octet de photo ne change et aucun sidecar n’est créé.

Avec l’accord, l’écriture suit [ecriture-mots-cles.md](ecriture-mots-cles.md). Elle ne crée ni ne réécrit de sidecar. Un échec d’écriture ne supprime pas `cull_keyword`.

Redémarrer l’application relit `cull_keyword` et le suivi d’écriture. Cela ne relit pas les fichiers à lui seul.

Deux bibliothèques ne partagent pas leurs lignes. Le même libellé y est deux `path_key` de deux portées, pas une identité globale.
