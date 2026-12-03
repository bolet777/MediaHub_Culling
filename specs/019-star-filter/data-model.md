# Modèle — note affichée, note externe, effacement

La migration `v11-file-rating` ajoute l'effacement à côté de `cull_rating` sans changer le sens des lignes 1 à 5 déjà écrites par la slice 018. L'ordre lexicographique des migrations laisse `v9-src-root-hidden` en dernier.

## Note Culling déjà livrée

`cull_rating(asset_id, stars, updated_at)`. `stars` vaut 1 à 5. L'absence de cette ligne, dans un catalogue déjà écrit, ne prouve pas un effacement. Elle ne crée pas de ligne `cull_rating_clear` à l'ouverture. `setRating(nil)` retire seulement la ligne d'étoiles, pour l'annulation d'un état qui n'avait pas d'effacement. Le bouton « Sans note » n'utilise ce retrait que lorsqu'aucune intention n'existe et que la note affichée est déjà « Sans note ».

Le rapprochement de la slice 018 continue de porter cette ligne et, lorsqu'il sera implémenté, la ligne d'effacement du même `asset_id`. Un effacement est une donnée de la personne : il entre dans `hasUserData`, il se déplace avec l'identifiant, et un conflit d'effacement se présente comme un conflit de note. Ce branchement est dans les tâches de lecture. Il ne change pas les décisions.

## Effacement explicite

Table proposée `cull_rating_clear` :

| Colonne | Sens |
|---|---|
| `asset_id` | même identifiant que la photo, clé primaire, sans clé étrangère, comme `cull_rating` |
| `observed_stars` | entier externe vu au moment du geste : -1, 0, 1 à 5, ou NULL si aucun champ |
| `observed_source` | `sidecar`, `file`, ou `none` |
| `cleared_at` | instant du geste |

Poser 1 à 5 supprime l'effacement. Effacer supprime `cull_rating` et écrit cette ligne. Les deux ne coexistent pas.

Une photo jamais notée n'a ni l'une ni l'autre.

## Note externe observée

Pas une table de vérité. Valeur calculée à la lecture des métadonnées, publiée avec la photo, comme les mots-clés :

| Fait | Sens |
|---|---|
| source | `sidecar` ou `file` ; absente si le champ manque |
| stars | -1, 0 ou 1 à 5 |
| contradictory | vrai si Microsoft ou ACDSee contredit `xmp:Rating` |
| unreadable | vrai si la relecture échoue alors qu'une valeur était déjà publiée |

Si une relecture échoue alors qu'une valeur mémorisable était déjà dans `src_file_rating` (étoiles, zéro, rejet, invalide, contradictoire), cette valeur est conservée et le drapeau d'échec est posé. L'identité devient `unreadable:` suivi du code conservé. Ce n'est pas une intention et ce n'est pas écrit dans `cull_rating`. Un sidecar retiré ne conserve pas l'ancien jeton de sidecar.

Le sidecar l'emporte s'il contient le champ. L'autre valeur est conservée pour l'inspecteur, pas pour le filtre.

## Note affichée

Calcul, sans colonne propre :

1. Ligne `cull_rating` : 1 à 5, provenance Culling. Écart si l'externe lisible diffère.
2. Sinon ligne d'effacement : « Sans note », provenance Culling. Conflit si l'externe lisible n'est plus `observed_stars` (NULL compris).
3. Sinon externe lisible, non contradictoire, de 1 à 5 : cette étoile, provenance fichier ou sidecar.
4. Sinon externe 0 : « Sans note », provenance fichier ou sidecar.
5. Sinon externe -1, invalide, contradictoire, illisible ou note intégrée non lue : état « À vérifier », avec son libellé. Une étoile Culling qui coexiste avec cet état reste affichée, et le libellé aussi.
6. Sinon : « Sans note », aucune provenance de fichier.

« Au moins n » ne retient que l'issue 1 lorsque son écart n'est pas un état « À vérifier ». « Sans note » retient les issues 2, 4 et 6 seulement si aucun état « À vérifier » n'est affiché. L'issue 5, et une étoile couverte par un tel état, entrent dans « À vérifier ». Sans filtre, toutes restent dans la bibliothèque.

« Reprendre la note du fichier » supprime `cull_rating` et `cull_rating_clear` pour les photos visées. Aucun fichier n'est modifié. L'annulation de groupe remet l'intention précédente, effacement compris, avec sa date d'origine.

## Écriture, hors livraison

Aucun état « écrit dans le fichier » n'est déduit de `cull_rating`. Un futur résultat d'écriture porte le chemin, l'instant, la valeur demandée et la valeur relue. Seule l'égalité des deux, avec les contrôles de conservation, autorise la phrase de succès. Cet état n'est pas créé par la slice de lecture.
