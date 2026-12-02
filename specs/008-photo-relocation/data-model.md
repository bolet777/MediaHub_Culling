# Data Model : Retrouver une photo renommée ou déplacée

**Statut (révisé le 2026-12-02, après la revue de l'utilisateur)** : migration `v7-relocation` **écrite et testée sur catalogues temporaires** pour la **livraison 1** ; **jamais exécutée sur le catalogue réel** par l'agent. Ce document décrit ce qui est **dans le code**. **La livraison 2 n'ajoute AUCUNE migration** (le schéma reste `v7`) : une proposition est **calculée à la demande, jamais stockée** ; une confirmation écrit dans `cull_relocation` ; un refus écrit dans `cull_relocation_veto` ; ce qu'une confirmation a réuni ou mis de côté est **enregistré dans le relevé JSON** (voir « Livraison 2 » en fin de document). Ce qui n'est pas écrit est signalé « non écrit ».

Principe (`research.md`, section 4) : **séparation partielle**. `src_asset.id` reste l'identité de la photo ; son **emplacement** devient modifiable par un rapprochement journalisé ; ses **observations** sont une table à part, recalculable ; les **départs**, le **journal** et les **refus** sont des données de l'utilisateur, à part.

## Migration `v7-relocation`

Ajoute **trois tables et leurs index**. **Aucun `ALTER TABLE`, aucune réécriture, aucune lecture de fichier.** Les tables des migrations `v1` à `v6` sont identiques (comparaison de `sqlite_master`) après la migration.

### `src_file_obs` (famille `src_`, **recalculable**)

Une ligne par photo **observée**, l'observation **la plus récente** (pas un historique).

| Colonne | Type | Contrainte | Sens |
|---|---|---|---|
| `asset_id` | INTEGER | PRIMARY KEY, `REFERENCES src_asset(id) ON DELETE CASCADE` | la photo. La cascade est voulue : tout se recalcule. |
| `file_no` | INTEGER | NULL permis | `st_ino` **utilisable** (voir ci-dessous) ; **NULL** si l'une des conditions manque |
| `volume_uuid` | TEXT | NULL permis | `volumeUUIDStringKey` de la racine, relevé à la découverte |
| `fs_kind` | TEXT | NOT NULL, `IN ('apfs','other')` | `statfs.f_fstypename` de la racine ; **tout ce qui n'est pas `apfs` est `other`** |
| `link_count` | INTEGER | NOT NULL, `>= 0` | `st_nlink` du fichier |
| `size` | INTEGER | NOT NULL, `>= 0` | taille en octets (`st_size`) |
| `mtime_ns` | INTEGER | NOT NULL | date de modification en **nanosecondes** (`st_mtimespec`) |
| `observed_at` | REAL | NOT NULL | instant où **ce triplet** (identifiant, taille, date) a été relevé **pour la première fois** à cet endroit ; **non réécrit** tant que le triplet ne change pas |
| `basis` | TEXT | NOT NULL, `IN ('observed','baseline')` | `baseline` : photo **déjà connue avant la 008**, première observation prise à la première découverte qui suit la mise à jour ; `observed` : photo née avec son observation, ou triplet qui a changé |
| | | `CHECK (file_no IS NULL OR (volume_uuid IS NOT NULL AND fs_kind = 'apfs' AND link_count = 1))` | un identifiant n'existe que sur un volume APFS connu et pour un fichier à un seul lien |

Index : `src_file_obs_by_file ON (volume_uuid, file_no) WHERE file_no IS NOT NULL`.

**Identifiant utilisable** (`SystemFileObserver`, un `stat` par fichier, aucune lecture de contenu) — **toutes** les conditions :

1. le fichier est **régulier** (`S_ISREG`) et `stat` a réussi ; `st_ino ≠ 0` et tient dans un entier signé 64 bits ;
2. le **système de fichiers de la racine est APFS** (`statfs`, `f_fstypename == "apfs"`) ;
3. l'**identité du volume est connue** : `volumeUUIDStringKey` de la racine, relevé **à chaque découverte** (jamais déduit du chemin) ;
4. le fichier est **sur le même appareil que la racine** (`st_dev` égal) : un sous-montage est exclu ;
5. `st_nlink == 1`.

Sinon `file_no` est **NULL** (« identifiant indisponible ») : l'observation existe (taille, date) mais **ne peut servir à aucun rapprochement automatique**. **HFS+ et tous les autres systèmes de fichiers sont dans ce cas en L1** : non pris en charge automatiquement, même si leurs identifiants sont stables sur le papier.

**Écriture** : par la découverte, dans la transaction de **chaque lot** de `upsertPhotos`, jamais ailleurs, **sans** dépendre de l'issue de la découverte. Règles par photo :

- pas d'observation et ligne nouvelle → `observed` ;
- pas d'observation et ligne déjà connue → `baseline` (initialisation prudente, voir « Anciennes données ») ;
- observation existante, **même identifiant utilisable des deux côtés, même taille, même date** → **rien n'est écrit** ;
- observation existante, **même identifiant utilisable**, taille ou date différentes (modification **sur place**) → réécrite, `observed_at` = maintenant, `observed` ;
- observation existante avec identifiant utilisable, nouvelle observation avec **un autre identifiant utilisable** → **changement d'identité au même chemin** : **rien n'est écrit** par le lot ; la découverte le **retient en mémoire** (`IdentityChange`) et c'est la fin d'une découverte **complète** qui le traite (section « Remplacement au même chemin ») ;
- tout autre cas (identifiant devenu indisponible, ou redevenu disponible) → réécrite, `observed_at` = maintenant, `observed`.

### `cull_relocation` (famille `cull_`, **données de l'utilisateur**)

Un **départ** (`open`), un **rapprochement** (`applied`, puis éventuellement `undone`). Aucune clé étrangère vers `src_asset`, comme `cull_decision` et `cull_member` : la ligne survit à la suppression de la ligne de photo.

| Colonne | Type | Contrainte | Sens |
|---|---|---|---|
| `id` | INTEGER | PRIMARY KEY AUTOINCREMENT | |
| `photo_id` | INTEGER | NOT NULL, `> 0` | `src_asset.id` de la photo partie |
| `state` | TEXT | NOT NULL, `IN ('open','applied','undone','forgotten')` | `forgotten` est accepté par le schéma mais **jamais écrit** (« Oublier » n'est pas implémenté) |
| `mode` | TEXT | NULL, `IN ('auto','confirmed')` | non NULL si `applied` ou `undone` ; `confirmed` : confirmation ou rattachement à la main de l'utilisateur (L2) |
| `cause` | TEXT | NOT NULL, `IN ('disappeared','replaced')` | pourquoi le départ : fichier **introuvable** à son chemin, ou **autre fichier au même chemin** (identifiant changé) |
| `from_library`, `from_path` | INTEGER, TEXT | NOT NULL ; chemin relatif sans `/` initial, forme NFC | emplacement du départ |
| `from_size`, `from_mtime` | INTEGER, REAL | NOT NULL | dernière observation connue (ou, à défaut, la ligne de la photo) |
| `from_mtime_ns`, `from_file_no`, `from_volume_uuid`, `from_fs_kind`, `from_link_count`, `from_observed_at`, `from_basis` | | NULL permis | **dernière observation connue**, recopiée ; tous NULL si la photo n'avait **aucune** observation |
| `departed_at` | REAL | NOT NULL | instant du constat |
| `to_library`, `to_path`, `to_size`, `to_mtime_ns`, `to_file_no` | | NULL ; non NULL si `applied`/`undone` | nouvel emplacement et observation du fichier retrouvé |
| `resolved_at` | REAL | NULL ; non NULL si `applied`/`undone` | |
| `evidence` | TEXT | NULL ; JSON non NULL si `applied`/`undone` | relevé des signaux (`contracts/rapprochement-regles.md`, section 4) |
| | | `CHECK (state NOT IN ('applied','undone') OR (mode IS NOT NULL AND to_path IS NOT NULL AND resolved_at IS NOT NULL AND evidence IS NOT NULL))` | |

Index : `UNIQUE (photo_id) WHERE state = 'open'` (**un seul départ non résolu par photo**) ; `cull_relocation_by_library ON (from_library, state)`.

**Pas de colonnes `displaced_*`** : la décision écartée par un choix explicite et les lignes de collection en double sont enregistrées dans le **relevé** (`evidence.carry`), ce qui évite une migration (voir « Livraison 2 »).

### `cull_relocation_veto` (famille `cull_`, données de l'utilisateur)

| Colonne | Type | Contrainte |
|---|---|---|
| `photo_id` | INTEGER | NOT NULL, `> 0` |
| `cand_library` | INTEGER | NOT NULL |
| `cand_path` | TEXT | NOT NULL |
| `cand_size` | INTEGER | NOT NULL |
| `cand_mtime_ns` | INTEGER | NOT NULL |
| `at` | REAL | NOT NULL |
| | | `PRIMARY KEY (photo_id, cand_library, cand_path, cand_size, cand_mtime_ns)` |

En L1, **seul Défaire** écrit un veto : la paire (photo partie, fichier au nouvel emplacement **tel qu'il est**) n'est plus rapprochée automatiquement. Si le fichier change (autre taille ou autre date), le refus ne vaut plus.

## États de `cull_relocation`

```
(découverte COMPLÈTE : photo décidée absente de son chemin, ou autre fichier à son chemin)
        │
        ▼
     open ──── preuve forte, unique, observation antérieure valide ───► applied (auto)
                                                                          │ Défaire (la plus récente, si aucune
                                                                          │ modification utilisateur depuis)
                                                                          ▼
                                                                       undone ──► nouvelle ligne open (même photo) + veto
```

- **`open`** : la ligne de la photo dans `src_asset` **a été supprimée** ; la décision et les appartenances sont **intactes et inertes** (comme aujourd'hui). Réévalué à **chaque** découverte complète.
- **`applied`** : en vigueur ; la photo (`photo_id`) est à `to_path`. **Plusieurs** `applied` peuvent exister pour une même photo (déplacements successifs) ; seul le **plus récent** se défait.
- **`undone`** : défait ; l'historique reste ; une **nouvelle** ligne `open` est créée pour la photo partie.

## Valeurs en mémoire (pures, `CullingCore/Relocation.swift`)

- `FSKind` : `apfs`, `other`.
- `Observation` : `fileNo?` (déjà filtré : non NULL **seulement** si utilisable), `volumeUUID?`, `fsKind`, `linkCount`, `size`, `mtimeNs`, `observedAt`, `basis`. `Observation.init` **annule** `fileNo` si l'une des conditions 2, 3 et 5 manque : un identifiant n'existe pas sans elles.
- `RelocationDeparture` : `photoID`, `observation?`, `earliestDataAt?` (la plus ancienne date parmi `cull_decision.updated_at` et `cull_member.added_at` de la photo), `vetoes`.
- `RelocationPresent` : `photoID`, `path`, `observation?`, `hasUserData` (toute photo **présente** de la bibliothèque qui partage l'identité d'un départ).
- `RelocationEvidence` (Codable, v1), `RelocationVerdict` (`.automatic(candidateID, evidence)`, `.unresolved(reason)`), `RelocationUnresolvedReason` (`noObservation`, `unusableObservation`, `dataBeforeObservation`, `noCandidate`, `weakCandidate`, `ambiguous`, `vetoed`).
- `RelocationRules.match(departures:present:) -> [Int64: RelocationVerdict]` : **pure, déterministe**, sans disque ni base ; résultat indépendant de l'ordre des entrées.
- `RelocationSummary` : nombres de photos **retrouvées**, **mises à part** (dont **remplacées**), éventuel `skipped` (`suspectFolder`, `volumeChanged`).

## Algorithme (une seule transaction, après une découverte **complète**)

**Préconditions (R6)** : découverte **non annulée**, **sans erreur de lecture**, bibliothèque `online`, **identité du volume non contradictoire**, **dossier non suspect** (heuristique, voir `research.md`, section 8), et la découverte n'a pas échoué. **Sinon : aucune des étapes ci-dessous, aucune ligne supprimée, aucun départ, aucun rapprochement.**

1. `known` = lignes de la bibliothèque ; `stale` = celles dont le chemin n'est **pas** dans `seen`. « Avec donnée » = une décision **ou** une appartenance à une collection pour la photo.
2. **Remplacement au même chemin** : pour chaque `IdentityChange` (chemin revu, **autre identifiant utilisable** que celui enregistré) : si la photo **a des données**, elle devient un **départ** (`cause = replaced`, observation = **l'ancienne**, intacte), sa ligne est supprimée et une **nouvelle** ligne (nouvel identifiant) est créée au même chemin avec la **nouvelle** observation (`observed`). Sans données : l'observation est simplement remplacée.
3. **Départs** : chaque `stale` **avec** données devient un départ `open` (`cause = disappeared`, observation = la dernière connue, ou aucune). S'y ajoutent les `open` des découvertes précédentes.
4. **Suppression** des lignes `stale` (toutes : avec ou sans données ; leurs observations partent par cascade). C'est **exactement** ce que faisait `removePhotos`, hors le départ créé pour celles qui ont des données.
5. **Candidats** : photos **présentes et revues**, **sans donnée**, partageant l'identité (volume, identifiant) d'un départ. Recherche **indexée** (`src_file_obs_by_file`), jamais un produit cartésien.
6. `RelocationRules.match` → verdicts.
7. **Automatique** : supprimer la ligne **candidate** (sans donnée), puis **insérer ou mettre à jour** la ligne de la photo partie **avec son identifiant d'origine** (`INSERT … ON CONFLICT(id) DO UPDATE` : chemin, taille, date, état, extension) ; vérifier avant que l'identifiant **n'existe pas** pour une autre photo (I7) ; reprendre l'observation du candidat **en gardant** `observed_at` et `basis` de l'observation d'origine ; mettre à jour les **copies de contexte** `rel_path` de `cull_decision` et `cull_member` de cette photo ; passer la ligne `open` à `applied`.
8. **Non résolu** : la ligne `open` reste ; **rien** n'est attribué.
9. Valider. **Un échec à une étape annule tout** (R7).

Les **mots-clés, personnes et sidecars** d'une photo rapprochée sont **relus** par l'indexeur existant (sa ligne a été recréée sans `src_meta`) ; ils ne sont **jamais** une preuve d'identité.

**Remplacement au même chemin et identifiant inchangé** : **non détectable** (l'objet fichier est le même, le contenu a pu changer sur place). Taille ou date changées avec le **même** identifiant : la photo garde sa ligne et ses données (comportement actuel), son observation est réécrite avec un `observed_at` **récent** — ce qui **interdit** ensuite un rapprochement automatique de ses données **plus anciennes** (R12).

## Défaire (R10)

Pour le `applied` **le plus récent** de la photo `N`, en **une** transaction. **Aucun fichier n'est touché.** Elle est **refusée, avec une explication**, si une des conditions manque (**rien n'est alors écrit**) :

1. la ligne `applied` existe, est la plus récente de `N`, et `N` n'a pas déjà un départ `open` ;
2. la photo `N` existe encore **à `to_path`** de la même bibliothèque ;
3. son observation est **encore** celle du rapprochement (identifiant, taille, date) ;
4. **aucune décision de `N` n'a été modifiée depuis** (`cull_decision.updated_at > resolved_at`) ;
5. **aucune appartenance n'a été ajoutée depuis** (`cull_member.added_at > resolved_at`).

Une modification utilisateur postérieure n'est donc **jamais écrasée ni déplacée** : l'annulation s'arrête et le dit. Quand elle s'applique :

1. supprimer la ligne de `N` ; créer **une nouvelle photo** `M` au même emplacement (nouvel identifiant, **même observation**, sans donnée) ;
2. les décisions et appartenances de `N` **restent à `N`** (leurs copies de contexte reprennent `from_path`) ;
3. la ligne passe à `undone` ; une **nouvelle** ligne `open` est créée pour `N` (snapshot d'origine) ; le **veto** de la paire est écrit.

## Invariants (chacun a un test)

- **I1** Aucune photo n'a deux lignes `src_asset` ; aucune photo n'a deux observations.
- **I2** Un rapprochement **ne modifie ni `flag`, ni `updated_at`, ni `added_at`, ni `collection_id`** ; seules les copies de contexte (`lib_id`, `rel_path`) changent.
- **I3** Au plus un `open` par photo.
- **I4** Tout `applied` correspond à une ligne `src_asset` d'identifiant `photo_id` à `to_path` **au moment du rapprochement**.
- **I5** Un candidat sert **au plus une fois** par passage ; un départ est résolu **au plus une fois**.
- **I6** **Aucun octet n'est écrit hors du catalogue** (empreinte de dossier avant/après).
- **I7** Insérer un identifiant explicite ne **réutilise** jamais un identifiant qui désigne une autre photo ; un identifiant n'est jamais donné à une photo différente de celle qu'il désignait.
- **I8** Après une découverte **non** complète : `cull_decision`, `cull_member`, `cull_relocation` et `cull_relocation_veto` sont **identiques** à ceux d'avant ; `src_asset` ne perd **aucune** ligne ; les observations existantes ne sont **pas** réécrites pour un changement d'identité.
- **I9** Résultat de `match` indépendant de l'ordre des entrées ; aucun `.automatic` sans preuve forte, sans observation antérieure valide, ou avec une ambiguïté.
- **I10** Aucune décision ni appartenance **n'est supprimée** par la 008 (seules les copies de contexte changent).

## Anciennes données (aucune certification rétroactive)

- Les décisions et membres **déjà orphelins** avant la 008 n'ont **aucune observation** : ils restent **inertes**, comme aujourd'hui. **Aucune identité n'est imposée**, aucune observation d'aujourd'hui n'est présentée comme celle d'hier. Leur rapprochement guidé est une **slice suivante**.
- Les photos **présentes** à la migration reçoivent, à la première découverte, une observation `baseline` : elle dit seulement « **à cette date**, le fichier de ce chemin était cet objet fichier de cette taille ». **Elle ne dit rien sur le contenu au moment d'une décision plus ancienne.** C'est pourquoi **R12** n'autorise le rapprochement automatique que de données **postérieures** à `observed_at` : une décision antérieure à l'observation reste **non résolue** (elle pourra être traitée en slice suivante, avec confirmation).
- Un renommage fait **avant** la première découverte qui suit la mise à jour **n'est pas reconnu** (aucune observation du fichier d'origine).

## Ce que le modèle ne contient pas

- **Aucune empreinte** de fichier ni d'image ; `src_file_obs` pourra en recevoir **avec leur taille et leur date de validité**.
- **Aucun rapprochement entre bibliothèques**, **aucune lecture de l'index MediaHub**, **aucun historique d'observations** (une seule, la plus récente).
- **Non écrit** : « Oublier » un départ (état `forgotten`), rapprochement entre bibliothèques, nouvelle stratégie d'empreintes.

## Livraison 2 : ce qui s'ajoute **sans migration**

- **Propositions** : jamais stockées. `relocationProposals(inLibrary:)` lit les départs ouverts, leurs refus et **une seule passe** sur les photos présentes (filtrée par les couples taille/date et les chemins voulus) ; `RelocationProposalRules.propose` (pure) rend, pour chaque départ, **tous** les candidats (par pages : 20 groupes et 20 candidats par départ à l'affichage, **chaque page extensible** jusqu'au total, qui est toujours exact ; le reste est annoncé), triés par chemin puis identifiant. Raisons : (a) même taille **et** même date à la nanoseconde, avec l'identifiant de fichier **égal / différent / indisponible** ; (b) même chemin. Jamais un nom, une taille seule, une date seule.
- **Refus** (`Ce n'est pas la même`) : une ligne de `cull_relocation_veto` (la table de « Défaire ») avec le chemin, la taille et la date du candidat **tel qu'il est** ; `INSERT OR IGNORE`, donc idempotent. Si le candidat change (autre chemin, taille ou date), la clé change et la paire peut être reproposée.
- **Confirmation** (`confirmRelocation`), **une transaction** : revérifie une **empreinte** (identifiants, décisions avec leur date, collections avec leur date d'ajout, chemin, taille, date) de ce qui a été affiché ; refuse sans écrire (`changedSinceShown`) si elle diffère. Puis : l'ancienne photo du fichier (ligne `src_asset`) est supprimée ; la photo mise à part **reprend son identifiant** (garde I7 : l'identifiant ne désigne aucune ligne actuelle et a déjà été attribué) à l'emplacement du fichier ; sa décision et ses collections restent les siennes ; celles du fichier sont réunies selon les règles ci-dessous ; la ligne `cull_relocation` passe à `applied`, mode `confirmed`.
- **Décisions** : une seule décision d'un côté → elle est gardée ; deux décisions **égales** → gardée, celle du fichier journalisée comme écartée ; deux décisions **différentes** → choix explicite (`RelocationDecisionChoice`), sinon `choiceRequired` ; la décision écartée est journalisée. `flag` et `updated_at` ne sont **jamais réécrits** (seules les copies de contexte `lib_id` et `rel_path` suivent).
- **Collections** : union sans doublon ; une ligne du fichier déjà présente pour la photo est supprimée et journalisée (`droppedMembers`) ; les autres sont rattachées à la photo (`movedMembers`) ; `added_at` n'est pas modifié.
- **Relevé** (`evidence`, version **1** inchangée) : champs facultatifs `kind: "confirmed"` et `carry` (`RelocationCarry` : identifiant de l'ancienne photo du fichier, choix, décision finale et son origine, décisions écartées, collections déplacées ou retirées, collections finales). Un relevé de la livraison 1 se lit sans changement ; une version précédente de l'application ignore ces champs.
- **Défaire** une confirmation avec `carry` : refus `dataChangedSince` sans écriture si la décision ou les collections de la photo ne sont pas **exactement** celles laissées par la confirmation ; sinon la photo d'origine est remise à part avec ses données, le fichier redevient une **nouvelle** photo (nouvel identifiant) à laquelle on restitue sa décision et ses collections, et la paire est mise au veto (comme en L1).
- **Rattachement à la main** : même chemin d'écriture, règle `manual` dans le relevé quand aucun signal ne relie les deux ; recherche par pages de 40 résultats (total exact par `COUNT`, page extensible) dans la **même** bibliothèque, joker `%`, `_` et `\` échappés.

## Correction avant l'essai final : oubli protégé et listes par pages (aucune migration)

- **Oubli (005)** : `forgetMissingMembers(inCollection:)` ne supprime plus une appartenance dont la photo a un départ `open` dans `cull_relocation` (la photo mise à part n'a pas de ligne `src_asset`, donc l'ancienne requête la supprimait) ; la garde est **dans le catalogue**, donc aussi pour une confirmation déjà ouverte et pour toute autre commande. `fetchMissingMembers` signale `awaitsRelocation` ; `ManualCollectionSummary` porte `awaitingRelocationCount` et `forgettableCount`. La suppression d'une **collection entière** (005) retire encore ses appartenances, y compris celles de photos mises à part : geste explicite, inchangé.
- **Totaux et pages** : `relocationOverview` rend `appliedTotal`, `historyTotal`, `setAsideTotal` (requêtes `COUNT`) en plus de pages `LIMIT`ées (historique 50, mises à part 50) ; les propositions rendent `RelocationProposalPage` (`total`, `proposedDepartureIDs` : tous les départs qui ont une proposition, même non chargés, pour qu'un départ dont le groupe n'est pas chargé ne soit jamais montré « sans proposition »), la recherche `RelocationSearchPage` (`total`). Les anciennes signatures (`limit: 200`) subsistent comme enveloppes.
