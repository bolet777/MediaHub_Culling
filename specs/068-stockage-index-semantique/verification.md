# Vérification — slice 068

Base : `1d72203` (passe complète de 067 : 2 398 réussis, 81 ignorés, 0 échec).

## T001 — ligne de base (code actuel)

Filtre de `quickstart.md` : 122 tests (15 + 48 + 59), 1 ignoré, 0 échec.

Inventaire public (`SemanticIndex*.swift`) : 98 lignes, conservées pour comparaison.

`testConcurrentInitialOpenOrCreatePreservesFirstWrittenVector` sur le code actuel : 30/30 seul, 30/30 sous charge CPU. L'échec de 065 (`duplicate column name: encoding_session_id`) n'est pas reproductible sur demande ; cause établie à la lecture (research §3).

## T002-T004 — ouvertures concurrentes d'un index neuf

- Crochet interne `SemanticIndexPathCoordination.testingAfterInitialDatabasePoolOpen` (après création du pool, avant migrations, création initiale seulement). Interne : les crochets existants sont publics, en ajouter un public aurait changé la surface (FR-002).
- `SemanticIndexFileMutationTests.testSecondOpenWaitsForTheInitialBootstrapMigrations` sur l'ancien code : **échec**, la seconde ouverture se termine aussitôt avec `legacyFileWithoutInstanceID` (fichier présent, identité pas encore écrite).
- Correctif : `withExclusiveInitialFileBootstrap` teste l'indicateur de création en cours avant l'existence du fichier ; `awaitInitialFileBootstrap(databaseURL:)` appelé avant le test d'existence dans `open` et `openOrCreateWhileOpeningAdmissionHeld`. Le test passe.
- Filtre : 123 tests (15 + 48 + 60), 1 ignoré, 0 échec.

## T005-T009 — découpage

| Fichier | Lignes | Rôle |
|---|---|---|
| `SemanticIndex.swift` | 222 (1 343 avant) | types publics, handle, fermeture unique, façade statique |
| `SemanticIndex+Storage.swift` | 240 | opérations, une transaction par appel |
| `SemanticIndex+Encoding.swift` | 218 | protocole de commit (slice 041) |
| `SemanticIndexLifecycle.swift` | 368 | ouverture, création, effacement, quarantaine, refus |
| `SemanticIndexStore.swift` | 287 | SQL sur une connexion fournie |
| `SemanticIndexSchema.swift` | 115 | configuration, pool, migrations, identité |

- Protocole de commit comparé à l'original (`Self.` → `SemanticIndexStore.`) : deux différences seulement, `markAllStale` et `beginEncoding` appellent des instructions du store au SQL identique, dans la même transaction.
- Opérations : `register` et `storeFailed` lisent la ligne une fois au lieu de deux, dans la même transaction ; résultat identique.
- `pool` et `requireOpen()` passent de `private` à interne (module) ; rien de public.
- Inventaire `public` (`SemanticIndex*.swift`, commande de `quickstart.md`) : **diff vide** (98 lignes).
- Aucun `pool.read`/`pool.write` dans `SemanticIndexStore` ni `SemanticIndexSchema` (hors lecture d'identité, sur un pool temporaire comme avant).
- Filtre : 123 tests, 1 ignoré, 0 échec.

## T010-T011 — critères et clôture automatique

- SC-002 : inventaire public identique. SC-003 : tous les fichiers sous 500 lignes.
- SC-005 : `testConcurrentInitialOpenOrCreatePreservesFirstWrittenVector` 30/30 ; `testSecondOpenWaitsForTheInitialBootstrapMigrations` 30/30.
- Plafonds de localisation : 5 fichiers `CullingCore` ajoutés (0 chacun).
- Passe complète (`./Scripts/test.sh full`) : **2 399 réussis, 81 ignorés, 0 échec**. Localisation relancée après l'ajout des plafonds : 0 échec.
