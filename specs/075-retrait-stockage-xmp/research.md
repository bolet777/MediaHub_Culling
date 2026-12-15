# Research: Retrait du stockage `.xmp`

## Mesure avant (2026-12-15)

Catalogue de l'application de l'auteur, lecture seule (`sqlite3 -readonly`) :

| Mesure | Valeur |
|---|---|
| Lignes `src_sidecar` | 12 (photos non relues depuis 074) |
| `src_tag` avec `in_sidecar = 1` | 11 |
| `src_keyword` avec `container = 'sidecar'` | 8 |
| `src_person` avec `container = 'sidecar'` | 0 |
| `src_meta.source` | `image` 32 164, `none` 64 632, `sidecar` 5, `both` 2 |
| `src_file_rating.sidecar_token` non nul | 1 |
| `cull_keyword.failure_reason` « sidecar » | 0 |

## Décisions

- **Retirer plutôt que relire tout de suite** : la migration ne lit aucun fichier. Elle retire les valeurs lues des photos encore liées à un `.xmp` ; la lecture suivante les relit (même règle qu'une photo jamais lue). Les familles `cull_` ne bougent pas.
- **Recopier les tables** : SQLite ne retire pas une colonne prise dans une contrainte `CHECK` ou une clé primaire ; `src_keyword`, `src_person`, `src_tag` et `src_file_rating` sont recréées, copiées, puis renommées, index compris.
- **`src_tag.in_image` retiré aussi** : sans `.xmp`, il vaut toujours 1.
- **`src_meta.source` gardée** : la colonne sert encore (« image » ou « none ») ; sa contrainte autorise des valeurs qui ne sont plus produites, sans effet.
- **DDL historiques gardés** : les migrations v3, v6 et v11 créent toujours les anciennes formes ; v22 les transforme. Un catalogue neuf passe par les mêmes étapes qu'un ancien.
- **Ancien motif d'échec** : `sidecarChanged` (et `sidecar`, valeur française d'avant 050) devient `externalChange`, le motif le plus proche (« le fichier a changé pendant l'écriture »).
