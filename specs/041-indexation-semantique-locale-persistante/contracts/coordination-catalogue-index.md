# Coordination catalogue SQLite et index sémantique

Deux fichiers SQLite distincts : `catalog.sqlite` (`CullingCore/Catalog`) et `semantic-<uuid>.sqlite` (`SemanticIndex`). Aucune transaction distribuée.

## Ce que protège `FileActivitySerializer` (appels réels)

| Activité sous verrou | Fichier | Module |
|---|---|---|
| Découverte bibliothèque | catalogue (+ lecture disque) | `Discovery.swift` |
| Indexation mots-clés | catalogue | `KeywordIndexer.swift` |
| **Indexation sémantique** | index (+ lectures catalogue) | `SemanticIndexer.swift` |
| Écritures fichier / restauration / reprise | catalogue + photos | `MediaHubCullingApp.swift`, `FileWriteCoordination.swift` |

**Pendant** `SemanticIndexer.run` sous `FileActivitySerializer.shared` :

- aucune autre découverte, indexation mots-clés ou écriture fichier orchestrée par l’app ne s’exécute en parallèle ;
- `beginEncoding`, `commitValid`, `markStaleIfBindingDrift` et lectures `catalog.photo` / `catalog.photos` du **même run** sont sérialisées avec ces activités.

## Ce que le verrou ne couvre pas

- Le **travail d’encodage** (mock ou futur Core ML) s’exécute **hors** `FileActivitySerializer` : seuls `beginEncoding`, relecture `catalog.photo` et `commitValid` reprennent le verrou. Une autre activité sérialisée ou une mutation catalogue **hors** sérialiseur (ex. `TestCatalog.rawExecute`) peut donc s’intercaler pendant l’encodage.
- Les mutations catalogue **hors** sérialiseur (SQL direct, second processus) peuvent s’intercaler **pendant** l’encodage, entre la fin de l’encode et la lecture `catalog.photo` avant `commitValid`, ou pendant l’attente sur une barrière de test.

## Garantie transaction SQLite de l’index

Dans `commitValid`, une seule transaction sur le fichier sémantique :

- compare `encoding_seq` à la capture ;
- décide commit / rejet / `pending` / `stale` ;
- écrit le binding **de la capture** (source encodée), jamais un chemin relu après coup.

Cette transaction **n’inclut pas** le catalogue : la concordance s’appuie sur un instantané `Photo` passé à `commitValid`, lu **juste après** l’encode dans le même run sérialisé app.

## Fenêtre catalogue → index

Si une mutation catalogue **non sérialisée** survient pendant l’encodage :

1. `commitValid` compare la capture à `currentPhoto` lu après l’encode → `.sourceChanged` ou `.photoRemoved` ;
2. aucun `valid` avec binding obsolète n’est écrit ;
3. `servedEmbedding` continue d’exiger concordance **à la lecture** (contrôle définitif pour l’API).

Un état `pending` / `inProgress` résiduel après rejet **n’est jamais servi**.

## Reprise `inProgress`

`SemanticIndexer.run` **n’appelle pas** de reprise automatique. Au démarrage sans worker actif (futur `AppModel`), `SemanticIndexingRecovery.recoverAbandonedInProgress` remet à `pending` les lignes `inProgress` dont `encoding_session_id` n’appartient à aucune session enregistrée dans `SemanticEncodingSessionRegistry`. Une tâche encore vivante reste protégée même si `updated_at` est ancien.

## Modifications externes de fichiers

L’empreinte taille/date ne détecte pas un remplacement au même chemin avec mêmes attributs. Ce n’est pas une garantie contre toute altération hors catalogue.

## Couples DNG+JPEG

Le sérialiseur ne change pas la règle : séparer un couple ne modifie pas le binding JPEG analysé tant que `src_asset` correspondant est inchangé.

## Coordination par chemin d'index sémantique (`SemanticIndexPathCoordination`)

Fichier cible : `semantic-<catalog_instance_id>.sqlite` (et `-wal`/`-shm`).

| Scope | API | Couvre |
|---|---|---|
| Admission ouverture | `withOpeningAdmission` | Lecture identité `ai_meta`, création pool GRDB, migrations, `didOpen` |
| Admission session | `withSessionAdmission` | `SemanticEncodingSessionRegistry.register` pour un run `SemanticIndexer` |
| Mutation exclusive | `beginExclusiveFileMutation` / `endExclusiveFileMutation` | `erase`, `quarantineCorruptSemanticFile` (un seul titulaire ; deuxième refus `fileMutationInProgress`) |

**Ordre des verrous** : verrou `SemanticIndexPathCoordination` d'abord, puis lectures `SemanticIndexOpenHandleRegistry` / hooks sessions (jamais l'inverse). Aucun verrou chemin tenu pendant l'encodage image hors admissions courtes à l'ouverture du run.

**Garantie** : tant qu'une admission ouverture/session est active, ou qu'un handle est ouvert / une session enregistrée, aucune mutation exclusive ne démarre. Tant qu'une mutation exclusive est active, toute nouvelle admission ouverture/session est refusée (`fileMutationInProgress`). L'encodage lui-même n'acquiert pas de verrou chemin.

**Bootstrap initial** : pas de `FileManager.createFile` tronquant ; création SQLite via pool, sérialisée par `withExclusiveInitialFileBootstrap` sur `SemanticIndexPaths.coordinationPathKey` (suffixe des répertoires manquants conservé jusqu’à ancêtre existant, puis résolution symlink des parents).

**Fermeture handle** : `shutDownClosingOnce` — un seul `pool.close()` / `didClose` par instance même si `shutDown()` concurrent.

**Ouvertures concurrentes** : chaque `DatabasePool` sémantique utilise `busyMode = .timeout(5)` (secondes d’attente GRDB sur `SQLITE_BUSY` à l’ouverture/migration/écriture). Portée : **fichier sémantique uniquement** (pas le catalogue `catalog.sqlite`). `SQLITE_BUSY` non résolu → `databaseUnavailable`, pas quarantaine. Appel UI : `eraseSemanticIndex`, `servedSemanticEmbedding` et `applySemanticVectorSpaceChange` déportent l’I/O index hors `MainActor` ; l’attente busy ne bloque pas l’interface.

**Clés de chemin** : `SemanticIndexPaths.coordinationPathKey` résout les symlinks des répertoires parents existants (compatible `/var` → `/private/var` une fois matérialisé) pour coordination, registre handles et sessions.

**Limite processus** : coordination **in-process** uniquement (pas de verrou fichier OS entre processus distincts).