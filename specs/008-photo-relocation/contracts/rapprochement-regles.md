# Contrat : règles de rapprochement

**Statut (révisé le 2026-12-02)** : règles de la **livraison 1** (automatique, `RelocationRules`) et de la **livraison 2** (propositions, `RelocationProposalRules`, confirmation, refus, rattachement à la main ; marquées « L2 »), implémentées dans `CullingCore`. Ce contrat est la **référence des tests** : chaque règle a au moins un test qui échoue si on la casse.

Vocabulaire et tables : `data-model.md`. Raisons et alternatives : `research.md`.

## 0. Ce que « preuve forte » veut dire, et ne veut pas dire

La **preuve forte** est la conjonction d'un **identifiant de fichier du volume**, de la **taille** et de la **date à la nanoseconde**, relevés **avant** le départ et **après** l'arrivée. **Ce n'est pas une preuve absolue d'identité**, mais un **faisceau** dont les failles sont connues :

| Faille | Pourquoi elle existe | Ce qui la borne | Ce qui reste |
|---|---|---|---|
| **Réutilisation d'un identifiant** | un système de fichiers peut réattribuer le numéro d'un fichier supprimé ; APFS ne l'a pas fait dans l'essai (`research.md`, section 3), mais **rien ne le garantit** | la **taille** et la **date à la nanoseconde** doivent aussi être égales ; l'identifiant n'est jamais seul ; observation antérieure **valide** exigée (R12) | un fichier **différent** qui hériterait d'un numéro libéré **et** aurait même taille **et** même date à la nanoseconde serait pris pour l'original : **improbable, non exclu** |
| **Contenu modifié, signaux inchangés** | rien ne lit le contenu | une modification change presque toujours la date ; un fichier modifié **sur place** reçoit une nouvelle observation (R12) | une modification qui **restaure** la date (`touch -r`, outil de synchronisation) avec la même taille **n'est pas détectée** |
| **Même identifiant, contenu changé au même chemin** | l'objet fichier est le même (écriture sur place) | rien en L1 | **détection certaine hors périmètre sans stratégie supplémentaire** (empreinte de l'image : slice suivante B) ; les données restent à la photo, comme **avant** la 008 |
| **Liens durs** | deux chemins, un seul fichier : l'identifiant ne distingue pas les chemins | `st_nlink == 1` **lu sur le fichier lui-même**, **avant et après** (R2) : le système de fichiers compte **tous** ses liens, **y compris hors de la bibliothèque** | un lien créé **puis supprimé** entre deux observations laisse bien le même fichier : c'est le même objet |
| **Volume** | un autre disque peut être monté au même chemin ; un volume cloné ou restauré recrée les numéros | identité du volume **relevée à chaque découverte** ; garde de volume ; l'identifiant n'est comparé que **à volume égal** | un volume cloné **avec la même identité** et les mêmes numéros est indiscernable |
| **Système de fichiers** | seuls les numéros APFS ont été **vérifiés sur fichiers temporaires** | **APFS seulement** en L1 ; tout le reste = identifiant **indisponible** | HFS+, exFAT, réseau, iCloud, Dropbox : **non pris en charge automatiquement, non vérifiés** |

Le **chemin**, le **nom**, la **taille seule**, la **date seule**, la proximité de nom et l'ordre de découverte **ne sont jamais** une preuve (R4).

## 1. Règles

| Règle | Énoncé | Test |
|---|---|---|
| **R0** | Seules les photos qui portent une **décision** ou une **appartenance** sont suivies (départ) ; une autre est supprimée comme aujourd'hui. | `RelocationDiscoveryTests` |
| **R1** | **Preuve forte (rapprochement automatique)** : identifiant **utilisable** des deux côtés (APFS, volume connu, même appareil que la racine, `st_nlink == 1`) ET **égal** ET même volume ET taille égale ET date **égale à la nanoseconde** ET même bibliothèque ET extension de la même famille. | `RelocationRulesTests` |
| **R2** | **Unicité et liens durs** : un seul candidat ; ce candidat n'a **qu'un** départ ; aucune **autre photo présente** ne partage l'identifiant. **Cette dernière condition ne démontre pas l'absence de lien dur** (un lien peut être hors des chemins découverts) : la garantie est `st_nlink == 1` des **deux** observations (R1). Un fichier avec `st_nlink > 1` n'a **aucun** identifiant utilisable : jamais automatique. | `RelocationRulesTests`, `RelocationDiscoveryTests` (lien dur créé avant, après, hors bibliothèque) |
| **R3** | Une empreinte (slices suivantes) n'est utilisée que si taille et date enregistrées avec elle égalent celles du fichier comparé. Aucune empreinte en 008. | sans objet |
| **R4** | Ne suffisent **jamais**, seuls ou ensemble : chemin, nom, dossier, taille seule, date seule, taille + date sans identifiant, proximité de nom, ordre de découverte. | table : `.unresolved` |
| **R5** | **L2 (implémentée)** : propositions, **jamais appliquées seules**. (a) même taille **et** même date à la nanoseconde, identifiant de fichier égal, différent ou indisponible ; (b) même chemin. Jamais un nom, une taille seule ou une date seule. Un couple refusé n'est pas reproposé tant que le chemin, la taille et la date du candidat sont inchangés. Un candidat qui a le même identifiant de fichier qu'**un autre** départ n'est pas proposé pour celui-ci. Tous les candidats sont rendus (20 au plus), triés par chemin puis identifiant, aucun choisi. | `RelocationProposalRules.propose` (pure), `RelocationProposalRulesTests` |
| **R6** | **Rien** n'est départi, supprimé ni rapproché après une découverte **non complète** : annulée, `hadErrors`, dossier absent ou inaccessible, volume différent, dossier suspect, échec. L'heuristique du dossier suspect **s'ajoute** à ces contrôles, elle ne les remplace pas. | `RelocationGuardTests` : tables identiques (I8) |
| **R7** | **Une transaction** pour départs, rapprochements, suppressions, journal. | échec simulé : tables identiques |
| **R8** | **Conflit et ambiguïté : refus.** Un candidat qui porte **déjà** une décision ou une appartenance n'est **pas** un candidat ; deux candidats, ou deux départs pour un candidat : **aucun** n'est choisi. Rien n'est écrasé, rien n'est fusionné. **L2 (implémentée)** : la résolution est celle de l'utilisateur, jamais une règle : deux décisions différentes exigent un choix explicite (`choiceRequired` sinon), la décision écartée est journalisée dans le relevé et « Défaire » la restitue ; les collections sont réunies sans doublon ; aucune décision ni appartenance n'est écrasée en silence ; si l'état affiché a changé avant le geste, rien n'est écrit (`changedSinceShown`) ; « Défaire » une confirmation qui a réuni des données refuse si ces données ont changé depuis (`dataChangedSince`). | `RelocationDiscoveryTests`, `RelocationRulesTests` |
| **R9** | **Explication** : le relevé `evidence` (section 4) est enregistré ; le texte est **calculé** (section 5). | `RelocationExplanationTests` |
| **R10** | **Défaire** : une action, **sans toucher aucun fichier** ; refusée avec une explication si une décision ou une appartenance a changé depuis, si la photo a bougé ou changé, ou si ce n'est pas le rapprochement le plus récent ; **jamais d'écrasement** d'une modification utilisateur. | `RelocationCatalogTests` |
| **R11** | **Aucune écriture hors catalogue** : découverte et rapprochement ne lisent que `stat`, `statfs` et la clé de volume. | I6 : empreinte du dossier |
| **R12** | **Observation antérieure valide, sans certification rétroactive.** Un départ n'est apparié automatiquement que s'il avait une **observation avec identifiant utilisable**, **et** si **toutes** ses données (décisions et appartenances) sont **postérieures** à `observed_at` (`earliestDataAt >= observedAt`). Une photo connue avant la 008 reçoit une observation `baseline` : ses données **antérieures** restent **non résolues**. Une modification **sur place** (même identifiant, taille ou date changées) réécrit l'observation avec `observed_at` = maintenant : les données **plus anciennes** ne sont plus appariables automatiquement. | `RelocationRulesTests`, `RelocationDiscoveryTests` (données antérieures et postérieures à `baseline`) |
| **R13** | **Remplacement au même chemin (APFS).** Si une découverte **complète** voit au même chemin **un autre identifiant utilisable** que celui de l'observation enregistrée, et que la photo **a des données**, ces données sont **mises à part** (départ `replaced`) et **ne sont pas appliquées** au nouveau fichier, qui est une **nouvelle photo**. Même identifiant, ou identifiant indisponible d'un côté : **non détectable** (comportement antérieur conservé, déclaré). | `RelocationDiscoveryTests` |

## 2. Table de décision (L1)

`F` : identifiant utilisable des deux côtés. `=` égal, `≠` différent, `—` sans objet.

| Départ a une observation utilisable | Données postérieures à l'observation | F et identifiant | Taille | Date (ns) | Candidat sans donnée | Unicité (R2) | Verdict |
|---|---|---|---|---|---|---|---|
| oui | oui | = | = | = | oui | oui | **automatique** |
| oui | oui | = | = | = | oui | non (2 candidats, 2 départs, autre photo présente) | non résolu (`ambiguous`) |
| oui | oui | = | = | = | **non** (a une donnée) | — | non résolu (`noCandidate` : conflit refusé) |
| oui | oui | = | ≠ ou ≠ | — | oui | — | non résolu (`weakCandidate` : fichier modifié) |
| oui | oui | ≠ ou absent | = | = | oui | — | non résolu (`noCandidate` : une copie n'est pas le même fichier ; L2 : proposition) |
| oui | **non** | = | = | = | oui | oui | non résolu (`dataBeforeObservation`) |
| oui | oui | = | = | = | oui | oui, **mais paire refusée** (veto) | non résolu (`vetoed`) |
| **non** (inutilisable) | — | — | — | — | — | — | non résolu (`unusableObservation`) |
| **aucune observation** | — | — | — | — | — | — | non résolu (`noObservation`) |
| — | — | — | = seul | ≠ | — | — | non résolu (R4) |
| — | — | — | ≠ | = seule | — | — | non résolu (R4) |
| — | — | — | — | — | **même nom seulement** | — | non résolu (R4) |

Remarques :

- **Réécriture atomique** (éditeur qui écrit un temporaire puis renomme par-dessus) : le chemin est revu, l'identifiant **change** : c'est **indiscernable** d'un remplacement par une autre image. **R13 s'applique** : les données de l'ancienne photo sont **mises à part**. **Conséquence assumée** : une photo décidée puis **enregistrée par un éditeur qui réécrit atomiquement** perd, **à l'écran**, sa décision (elle reste enregistrée, à part, et ne sera pas appliquée toute seule). La L2 la proposera de nouveau au même chemin.
- Un original déplacé **à côté** d'un remplaçant (`photo.jpg` remplacée, l'ancienne version renommée `photo_orig.jpg`) : **R1** apparie l'original à `photo_orig.jpg` : ses données le suivent.

## 3. Ce qui est volontairement non résolu en L1

Rapprochement par **nom**, par **empreinte**, par **métadonnées modifiées**, **entre bibliothèques**, d'un orphelin **antérieur** à la 008, **tout** ce qui n'est pas APFS, les **propositions** et **confirmations** (L2), les **conflits** (L2).

## 4. Relevé de la preuve (`evidence`, JSON versionné, v1)

```json
{
  "basis": "observed",
  "candidates": 1,
  "mode": "auto",
  "observedAt": 1764658123.0,
  "rule": "R1",
  "signals": { "fileID": true, "mtime": true, "size": true },
  "v": 1,
  "values": {
    "fileNo": 47954399,
    "fsKind": "apfs",
    "linkCount": 1,
    "mtimeNs": 1764658123456789012,
    "size": 200000,
    "volumeUUID": "…"
  }
}
```

- Le relevé est **un fait** (ce qui a été égal, avec ses valeurs), jamais un jugement (« même image »).
- **Aucun chemin n'y est écrit** : il est dans `from_path` et `to_path`.
- Une version inconnue de `v` est **lue sans erreur** et affichée comme « Preuve enregistrée par une autre version de l'application » : aucune interprétation, aucune suppression.

## 5. Textes d'explication (calculés, purs, testés)

| Cas | Texte |
|---|---|
| Automatique, observation `observed` | « Même fichier sur le disque : même identifiant, même taille et même date de modification qu'avant son déplacement. » |
| Automatique, observation `baseline` | idem, puis : « Référence prise le {date} ; le contenu au moment de votre décision n'est pas vérifiable. » |
| Mise à part, `disappeared` | « Le fichier n'est plus à cet emplacement et aucun fichier ne le remplace avec certitude. Vos décisions et vos collections sont conservées. » |
| Mise à part, `replaced` | « Un autre fichier occupe maintenant cet emplacement (identifiant différent). Vos décisions et vos collections sont conservées à part et ne lui sont pas appliquées. » |
| Défaire refusé | un texte par raison (voir `rapprochements-interface.md`) |

**Jamais** : « identique » sans critère, « reconnue » (suggère une IA), « fusionnée », « retrouvée à coup sûr », « même image », « prouvé ».

## 6. Ce que les tests doivent pouvoir détecter (mutations)

M01 R1 sans l'égalité de la date ; M02 R1 sans l'égalité de la taille ; M03 R1 acceptant `fs_kind = other` ; M04 R2/R1 sans contrôle de `st_nlink` ; M05 R2 sans « un seul départ pour le candidat » ; M06 R4 : un nom identique suffit ; M07 *(L2, non écrite)* ; M08 R6 : rapprochement après annulation ; M09 R6 : rapprochement après `hadErrors` ; M10 R7 : écriture hors transaction ; M11 R0 : suivi des photos sans donnée ; M12 I2 : le rapprochement réécrit `updated_at` ; M13 R10 : le défaire ignore une décision modifiée depuis ; M14 R10 : pas de veto ; M15 résultat dépendant de l'ordre ; M16 *(L2, non écrite)* ; M17 R12 : données antérieures acceptées ; M18 R13 : un autre identifiant au même chemin garde les décisions ; M19 la garde de dossier suspect supprime quand même.
