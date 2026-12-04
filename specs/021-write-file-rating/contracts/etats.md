# Contrat — note locale et état d'écriture

Deux faits, deux lignes. La note locale est `cull_rating` (1 à 5) ou `cull_rating_clear` (effacement explicite). L'état d'écriture est `cull_file_write`. L'un ne remplit pas l'autre. `src_file_rating` reste la note lue, pas une écriture.

Poser une note, « Reprendre la note du fichier », filtrer, actualiser et relancer ne changent pas `EtatEcriture.kind` et n'appellent pas `RatingFileWrite.ecrire`.

| Ligne | Ce que la personne voit | Fait |
|---|---|---|
| Étoiles et « Sans note » | la note affichée déjà livrée, ou « À vérifier » | note locale si une intention existe, sinon note lue. Aide : la notation n'écrit rien dans le fichier |
| État du fichier | l'un des quatre libellés ci-dessous | `EtatEcriture.kind` seulement |

| Libellé | `EtatEcriture.kind` | Condition |
|---|---|---|
| Note enregistrée dans Culling | `local` | Aucune écriture demandée, ou restauration explicite réussie |
| Écriture en attente | `pending` | Le remplacement est commencé, la relecture n'a pas encore conclu |
| Valeur écrite, puis écart ou fichier périmé | `verified` | Relecture conforme. Le texte nomme « n étoiles écrites dans le fichier » ou « Sans note écrit dans le fichier ». Une valeur locale différente est dite. L'absence d'intention et l'effacement explicite ont chacun leur phrase. Revenir à la valeur écrite retire l'écart. Une taille ou une date de catalogue différente de l'adoption dit que le fichier a changé. L'affichage ne relit pas les fichiers et ne passe pas `kind` à `verified`. |
| Conflit ou échec | `failed` | `failureReason` : `formatRefused`, `externalChange`, `preservation`, `unreadable`, `interrupted`, `access`. Le libellé nomme la raison. Le fichier n'est pas annoncé modifié |

`verified` n'est pas déduit d'une égalité entre la note locale et la note lue. Une note déjà présente dans le fichier, écrite ailleurs, reste une lecture.

Le geste « Écrire dans le fichier » envoie la note locale : 1 à 5, ou `nil` pour un effacement explicite. Il n'est pas proposé quand la lecture est « À vérifier » et qu'aucune intention de 1 à 5 ou d'effacement n'est enregistrée. « Annuler l'écriture » n'apparaît que si `SauvegardeEcriture.restaurable` est vrai. Une photo à la fois. Une sélection groupée n'écrit pas.

PNG, HEIC, DNG, GIF, WebP et un JPEG hors structure prise en charge : le geste répond `formatRefused`. Aucun sidecar.

W07 : la ligne des étoiles ne dit pas que le fichier contient la note. Seule la ligne d'état le dit, et seulement pour `verified`.
