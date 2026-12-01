# Data Model: Collections intelligentes par mot-clé

Le modèle étend le catalogue privé (`src_root`, `src_asset`, `cull_decision`,
`src_meta`, `src_sidecar`, `src_keyword`, `src_tag`) par **une migration**
(`v4-cull-collection`) qui ajoute **une table** de la famille `cull_`. Les
migrations `v1` à `v3` ne sont pas modifiées. `cull_decision` et les tables `src_`
ne sont jamais touchées par ce code (SC-005, SC-006).

Contrairement aux tables `src_` de la slice 003, `cull_collection` n'est **pas
recalculable** : elle contient des choix de l'utilisateur. Effacer l'index des mots-clés
ne la touche pas, et rien ne l'efface automatiquement.

## `cull_collection`

| Colonne | Type | Contrainte | Rôle |
|---|---|---|---|
| `id` | INTEGER | PK AUTOINCREMENT | identifiant, jamais réattribué |
| `library_id` | INTEGER | NOT NULL, > 0, **sans clé étrangère** | bibliothèque propriétaire (`src_root.id`) ; voir `research.md`, section 4 |
| `name` | TEXT | NOT NULL, 1 à 80 caractères | nom affiché, forme NFC, espaces de bord retirés |
| `name_key` | TEXT | NOT NULL, non vide | clé d'unicité : le nom en NFC, minuscules, accents conservés |
| `kind` | TEXT | NOT NULL, `smart` \| `manual` | type. Cette slice n'écrit que `smart`. `manual` est **réservé** à la slice suivante : SQLite ne sait pas élargir une contrainte `CHECK` sans reconstruire la table |
| `rule_version` | INTEGER | NOT NULL si `smart` | version de la règle, lue sans analyser le JSON |
| `rule_json` | TEXT | NOT NULL si `smart` | règle (section suivante) |
| `created_at` | REAL | NOT NULL | date de création |

Contraintes : `UNIQUE (library_id, name_key)` ; `CHECK (kind = 'manual' OR (rule_version IS NOT NULL AND rule_json IS NOT NULL))`.
Index : `cull_collection_library ON cull_collection(library_id)`.

Pas de `parent_id`, de `uses_ai`, de position ni de table de membres : l'architecture
les prévoit (`docs/02-architecture.md`, section 6) ; ils viendront avec la fonction qui
les utilise (constitution IV).

## Règle, version 1

```json
{"match":"all","rules":[{"descendants":true,"field":"file.tag","op":"is","value":["Lieux","Architecture"]}],"version":1}
```

Reconnue **seulement** si : `version == 1` (et `rule_version == 1`), `match == "all"`, exactement
une règle, `field == "file.tag"`, `op == "is"`, `descendants == true`, `value` = liste non
vide de chaînes non vides. Tout autre cas est **non reconnu** : la ligne est conservée, jamais
évaluée, jamais réécrite (FR-015). La clé du mot-clé est calculée à l'usage :
`KeywordNormalization.key(of: value)`.

À l'écriture, `rule_json` est produit par un encodeur à clés triées : deux collections de même
règle ont le même JSON (comparaison et tests stables).

## Ce que la slice lit (sans écrire)

| Besoin | Source | Remarque |
|---|---|---|
| Photos d'une collection | la requête du filtre (`fetchPhotoIDs(libraryId:pathKey:)`, `src_tag` joint à `src_asset`) | une seule source de vérité avec le filtre (FR-008) |
| Nombre d'une collection | `COUNT` de cette même requête | provisoire pendant une découverte ou une lecture (FR-010) |
| Limite IPTC | `keywordReadLimits(inLibrary:)` | mention de la barre, inchangée |

## Invariants et leur vérification

| Invariant | Vérifié par |
|---|---|
| V1 : `name_key` est unique par bibliothèque, même en cas de course | index unique (test de catalogue : deux créations de noms équivalents, la seconde échoue sans rien écrire) |
| V2 : créer, renommer, supprimer n'écrit ni `cull_decision`, ni `src_*` | test d'octets (lignes avant et après) |
| V3 : seule la table `cull_collection` est ajoutée, `v1` à `v3` intactes | test de schéma (liste des tables, SQL des tables existantes) ; `RelaunchTests` mis à jour |
| V4 : une règle non reconnue survit à la lecture, au renommage et au relancement | test de catalogue (ligne écrite à la main par SQL de test) |
| V5 : une collection d'une bibliothèque n'est jamais listée pour une autre | test de catalogue |
| V6 : le nombre est celui du filtre | test : nombre == `photoIDs(...).count` sur chaque mot-clé des fixtures |
| V7 : supprimer une bibliothèque ne cascade pas (pas de clé étrangère) | test : insertion d'une collection pour un `library_id` quelconque acceptée ; la fonction de retrait n'existe pas (hors périmètre) |

## Ce qui n'est pas dans le modèle

Membres (slice suivante), règles combinées, portée multi-bibliothèques, historique de
modifications, couleurs, icônes, ordre manuel.
