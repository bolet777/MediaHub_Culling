# Modèle : cache de vignettes borné

Règles pures, sans entrée-sortie. Les nombres sont ceux de [spec.md](spec.md). `ThumbnailLoader` les applique ; il ne les réinvente pas.

Les chargeurs construits avec le même chemin de dossier partagent un magasin : mémoire, index, écritures en cours et limiteur de décodage. Deux instances ne reçoivent pas chacune le plafond. Un autre dossier, même dans le même processus, a son propre magasin. Un chemin qui est un lien n’est pas fusionné avec sa cible : la purge y est refusée.

## ThumbnailCost

| Champ | Contrainte |
|---|---|
| `decodedBytes` | entier ≥ 0, égal à `bytesPerRow × height` du tampon décodé |

Une entrée avec `decodedBytes` supérieur à `MemoryBudget.singleEntryLimitBytes` n’est pas insérée. Elle peut être rendue à l’appelant.

## MemoryBudget

| Champ | Contrainte |
|---|---|
| `limitBytes` | 268 435 456 (256 Mio) |
| `singleEntryLimitBytes` | 8 388 608 (8 Mio) |

`admit(cost, resident, recency)` lâche les clés les moins récentes tant que `resident + cost` dépasse `limitBytes`, puis accepte si `cost` ≤ `singleEntryLimitBytes` et si le total résultant ≤ `limitBytes`. Une clé lâchée n’est qu’une clé mémoire : le fichier disque n’est pas concerné par cette opération.

## DiskBudget

| Champ | Contrainte |
|---|---|
| `limitBytes` | 1 073 741 824 (1 Gio) |
| `singleFileLimitBytes` | 2 097 152 (2 Mio) |
| `temporaryOvershootBytes` | 16 777 216 (16 Mio) |

Un fichier dont la taille dépasse `singleFileLimitBytes` n’est pas une entrée conservée. La somme des entrées gérées plus les temporaires vivants peut atteindre `limitBytes + temporaryOvershootBytes` seulement pendant que ces temporaires sont encore des écritures lancées. Une fois ces écritures finies, la somme des entrées gérées doit revenir à `limitBytes` ou moins. Les fichiers obstacles ne sont pas dans cette somme et ne sont pas des victimes.

## CacheEntry

| Champ | Contrainte |
|---|---|
| `key` | 64 caractères hexadécimaux, ceux de la clé actuelle |
| `relativeName` | `key` + `.jpg` |
| `byteCount` | entier ≥ 0 et ≤ `DiskBudget.singleFileLimitBytes` pour une entrée conservée |
| `lastUsed` | instant d’usage ; à l’adoption, date de modification du fichier |

La clé continue d’identifier bibliothèque, chemin, taille, date et côté. Ce modèle n’ajoute pas de champ.

## RecencyIndex

Table `key → (byteCount, lastUsed)` des entrées gérées, plus l’ensemble des chemins temporaires vivants.

| Transition | Règle |
|---|---|
| Lecture connue | met à jour `lastUsed` en mémoire, sans lister le dossier |
| Écriture terminée | insère ou remplace `byteCount` et `lastUsed`, retire le temporaire |
| Écriture interrompue | le temporaire reste enregistré jusqu’à une purge où il n’est plus vivant |
| Index illisible | une lecture du dossier reconstruit la table depuis les noms adoptables et leur date de fichier |
| Purge | retire d’abord les temporaires sans écrivain, puis les `lastUsed` les plus anciens, jusqu’au plafond ou jusqu’à ce qu’il ne reste que des obstacles. Une entrée en cours de lecture ou d’écriture est sautée |

## PathGuard

Une suppression n’est proposée que si toutes les conditions tiennent :

1. Le dossier de cache résolu est un vrai dossier, pas un lien, et il est exactement le dossier `thumbnails` sous `Caches/MediaHubCulling` de l’utilisateur, ou un dossier de test explicitement injecté qui n’est pas un lien.
2. Le candidat est un fichier régulier, pas un lien.
3. Le chemin résolu du candidat a le dossier de cache résolu comme préfixe strict.
4. Le candidat est une `CacheEntry.relativeName` choisie par la purge, ou un temporaire enregistré sans écrivain.

Sinon la purge est refusée en entier (dossier illégal) ou le candidat est un obstacle (fichier inattendu). Un lien n’est jamais une victime, et sa cible n’est pas ouverte pour être effacée.

## PurgeOutcome

| Issue | Sens |
|---|---|
| `withinBudget` | rien à retirer |
| `purged` | des entrées gérées ou des temporaires ont été retirés, le plafond est tenu |
| `blockedByForeign` | des entrées gérées ont été retirées autant que possible, un obstacle empêche le plafond |
| `refused` | le dossier résolu n’est pas un cache légitime : rien n’a été retiré |
| `incomplete` | une suppression a échoué : les victimes suivantes de cette passe sont arrêtées, l’affichage n’est pas en cause |

`blockedByForeign` et `incomplete` sont des échecs de nettoyage signalés, pas des erreurs de lecture d’image.
