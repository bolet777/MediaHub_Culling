# Vérification : Retrait du stockage `.xmp`

## Mesure avant

Catalogue de l'auteur, lu en lecture seule le 2026-12-15 :

- 12 lignes `src_sidecar` ;
- 8 mots-clés venus d'un `.xmp` ;
- 11 étiquettes `in_sidecar` ;
- 0 personne venue d'un `.xmp` ;
- 1 jeton `sidecar_token` ;
- 0 échec `cull_keyword` « sidecar ».

Au total, **11 photos** sont encore liées à un `.xmp`. À la prochaine ouverture de l'application, la migration v22 retire leur lecture, et la lecture suivante les relit depuis l'image seule.

## Test rouge avant le changement (T001)

`NoSidecarStorageMigrationTests` part d'un catalogue d'avant 075, recréé dans le test. Sur le code d'avant, il échoue 11 fois : la table, les colonnes et les valeurs `.xmp` sont toujours là.

## Sabotages (T002)

Les deux sabotages ont été faits dans une copie jetable des sources, puis la copie a été supprimée. Le dossier de travail n'a pas changé.

| Sabotage | Résultat |
|---|---|
| La ligne `src_meta` d'une photo liée à un `.xmp` n'est plus retirée. | `NoSidecarStorageMigrationTests` échoue : la photo n'est pas à relire. |
| Le motif `sidecarChanged` n'est plus renommé. | `NoSidecarStorageMigrationTests` échoue : `cull_keyword` garde `sidecarChanged`. |

## SC-001

`grep -i sidecar Sources` ne renvoie plus que :

- la DDL historique des migrations v3, v6 et v11 ;
- la migration v22 (`CatalogSidecarStorageRemoval.swift` et son enregistrement) ;
- la lecture tolérante des anciens codes d'échec `"sidecar"` et `"sidecarChanged"` (`KeywordWriteFailureKind`), qui deviennent `externalChange`.

## SC-002

La migration est testée sur un catalogue d'avant 075. Après ouverture :

- `src_sidecar` a disparu, ainsi que les colonnes `container`, `in_image`, `in_sidecar`, `sidecar_token` et `sidecar_failed` ;
- les index sont recréés ;
- la photo liée à un `.xmp` a perdu ses lignes `src_` et elle est seule à relire ;
- l'autre photo garde les siennes ;
- la note de fichier est gardée ;
- les tables `cull_` sont identiques ;
- `PRAGMA foreign_key_check` est vide ;
- v9 reste la dernière migration.

## Passe complète (SC-003)

`./Scripts/test.sh full`, 2026-12-15 : **2 412 réussis, 82 sautés, 0 échec**.

C'est 6 tests de moins qu'en 074. Les tests propres aux `.xmp` sont retirés ou fusionnés : relecture unique d'une photo liée, avis « `.xmp` illisible, ambigu, écarté », jeton de note annexe, provenance « sidecar », conteneur des personnes. `NoSidecarStorageMigrationTests` est ajouté et couvre la relecture.

## Écarts

- **Textes corrigés.** Quatre textes visibles (fr et en) disaient encore « Seul un sidecar l'est » ou parlaient de noms lus dans un sidecar. C'était faux depuis 074. Leur valeur est corrigée, leur clé ne change pas. Les 8 clés propres aux sidecars sont retirées.
- **Plafond des littéraux.** Le SQL de la migration contient les mots « image » et « sidecar ». Il est exempté avec la justification `catalog_migration_sql`.
- **Tests de migration rejouée.**
  - `KeywordCatalogTests` rejoue v3, v6 et v22 ensemble.
  - `PeopleModelTests` simule un catalogue de la 005 en retirant les lignes de personnes au lieu des tables. Rejouer v6 seule recréerait l'ancienne forme de `src_person`.
- **Comptes de migrations.** `PeriodIndexTests` et `RelocationCatalogTests` passent de 21 à 22.
