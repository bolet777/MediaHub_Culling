# Data Model : Grandes bibliothèques, grille et écritures par lots

**Date** : 2026-12-02. **Statut** : brouillon à relire. **Aucune table, aucune migration, aucune colonne** : le catalogue reste en `v7`. Tout ce qui suit est **en mémoire** (types de résultat, règles pures) ou une **nouvelle fonction** sur des tables **existantes** (`src_meta`, `src_sidecar`, `src_keyword`, `src_tag`, personnes, `src_asset`). Les noms sont **proposés**.

## 1. Règles pures (testables sans catalogue ni AppKit)

### `GridUpdatePlan` (`CullingMedia`)

```text
enum GridUpdatePlan: Equatable {
    case unchanged
    case cells(removals: [Int], insertions: [Int], reloads: [Int])   // removals : indices de l'ANCIENNE liste ; insertions et reloads : indices de la NOUVELLE
    case reload
    static func make(old: [Photo], new: [Photo], maximumIndividual: Int) -> GridUpdatePlan
}
```

Invariants (testés en table **et** par séquences pseudo-aléatoires à graine fixe, contre un **modèle de référence** qui applique le plan et compare à la nouvelle liste) :

| # | Invariant |
|---|---|
| P1 | `old == new` (valeurs comprises) ⇔ `.unchanged`. |
| P2 | `.cells` : retirer `removals` de `old` puis insérer, aux places `insertions`, les photos de `new` donne **exactement** `new` (identifiants, ordre). |
| P3 | `.cells` n'est produit que si les identifiants **communs** ont le **même ordre relatif** dans `old` et `new`. |
| P4 | `.cells` n'est produit que si `removals.count + insertions.count ≤ maximumIndividual`. |
| P5 | `reloads` ne contient que des indices de `new` dont l'identifiant est **commun** et dont la valeur `Photo` **diffère**. |
| P6 | Identifiant en **double** dans `old` ou `new` ⇒ `.reload` ; **aucun arrêt**. |
| P7 | Coût **linéaire** en `old.count + new.count` : pas de `difference(from:)`, pas de recherche linéaire dans une boucle. |
| P8 | Résultat **déterministe** : mêmes entrées, même plan. |

### `DiscoveryBatchSchedule` (`CullingMedia`)

`sizes(first: Int, maximum: Int)` : suite `first, 2·first, 4·first, …` bornée par `max(first, maximum)`. Invariants : la première taille est `first` ; la suite est **croissante** puis **constante** ; aucune taille inférieure à `first` ; `first = 20`, `maximum = 500` donne 20, 40, 80, 160, 320, 500, 500, … (**44 lots** pour 20 000 photos).

### `IndexerBatchPolicy` (`CullingMedia`)

`shouldWrite(waiting: Int, elapsedSinceLastWrite: TimeInterval, readFinished: Bool) -> Bool` : `waiting ≥ batchSize` **ou** `elapsed ≥ maximumWriteDelay` **ou** `readFinished`, **et** `waiting > 0`. **Aucune** autre entrée : en particulier, elle ne sait rien d'une minuterie. Le **point d'appel** (après la lecture d'une photo) est dans l'indexeur ; il est testé avec une horloge et un lecteur injectés (contrat § 4).

## 2. Résultats de catalogue (`CullingCore`)

```text
enum KeywordBatchOutcome {
    case validated(results: [KeywordWriteResult])
    case photoFailed(validated: [KeywordWriteResult], photoID: Int64, error: Error)
    case batchFailed(Error)
    case commitFailed(Error)
}
func writeKeywordReads(_ reads: [(read: PhotoKeywordRead, photoID: Int64)]) -> KeywordBatchOutcome
```

- `results[i]` correspond à `reads[i]` ; dans `photoFailed`, il contient les photos **traitées avant** l'échec (la photo en échec et les suivantes n'y sont pas) ; dans `batchFailed` et `commitFailed`, **aucun** résultat n'est exposé : une photo **jamais** comptée.
- `KeywordWriteResult` (`.written`, `.stale`, `.photoNotFound`) est **inchangé**.
- Invariants **K1** à **K9**, vérifiés par `KeywordBatchWriteTests` :

| # | Invariant |
|---|---|
| K1 | Une **seule** transaction est ouverte par appel non vide ; **aucune** pour une entrée vide. |
| K2 | Chaque photo écrite l'est **entièrement** (toutes ses tables) ; une photo en échec **n'a aucune** ligne nouvelle ni modifiée. |
| K3 | `.stale` : la lecture existante est **intacte** ; comparaison et écriture dans la **même** transaction. |
| K4 | `.photoNotFound` : rien d'écrit pour cette photo ; les autres du lot sont écrites. |
| K5 | `photoFailed` : les photos **précédentes** du lot sont validées et complètes ; les suivantes **absentes** ; l'issue finale devient `commitFailed` si la validation échoue ensuite. |
| K6 | `batchFailed` et `commitFailed` : **aucune** ligne des photos du lot n'est différente d'avant (relevé complet des tables avant / après). |
| K7 | `cull_decision` et `cull_member` **identiques** avant / après (relevé complet). |
| K8 | Même photo deux fois : traitée **dans l'ordre** ; une photo n'est comptée `.written` que si **cette** écriture a eu lieu. |
| K9 | Un lot d'**une** photo donne les **mêmes** lignes et le même résultat que `writeKeywordRead` (équivalence). |

## 3. État de l'indexeur (en mémoire, par passe)

| Champ | Rôle |
|---|---|
| `waiting: [(read, photoID)]` | photos **lues** non encore rangées |
| `lastWrite: Date` | début de la lecture, puis fin du dernier rangement (horloge injectée) |
| `done: Int` | photos d'**écritures validées** ; **aucun** autre incrément |
| `failed`, `notReread` | comme aujourd'hui ; `failed` ne compte que des photos validées |
| `progress(done + écartées, total)` | **jamais** supérieur aux photos validées + écartées (W2) |

Rien de cela n'est persisté.

## 4. Ce qui ne change pas

Schéma `v1` à `v7` ; `writeKeywordRead` (signature, erreurs, résultats) ; `upsertPhotos` (une transaction par appel, observations 008 incluses) ; `reconcileAfterCompleteDiscovery` ; décisions, collections, appartenances ; lecture des fichiers ; miniatures ; identité des photos ; `AppModel` (aucun nouvel état publié attendu).
