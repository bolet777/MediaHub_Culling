# Research — slice 068

## 1. Découpage de `SemanticIndex.swift`

| Lignes | Contenu | Destination |
|---|---|---|
| 1-93 | types publics (erreurs, états, empreinte, ligne stockée, résultats d'ouverture, refus, effacement) | `SemanticIndex.swift` (inchangés) |
| 94-180 | handle : pool, fermeture unique, `requireOpen`, crochets d'essai | `SemanticIndex.swift` |
| 122-136, 874-967 | configuration, ouverture du pool, migrateur, identité | `SemanticIndexSchema` |
| 183-540 | open, refus, erase, create, openOrCreate (+ variantes « admission tenue »), quarantaine, fichiers | `SemanticIndexLifecycle` ; façades publiques d'une ligne dans `SemanticIndex` |
| 542-872 | opérations (enregistrement d'espace, reprise, écritures, lectures, corpus) | `SemanticIndex+Storage.swift` (transactions) + `SemanticIndexStore` (SQL) |
| 969-1074, 1307-1343 | aides SQL privées (ligne, upsert, conversions, époque, pending, stale) | `SemanticIndexStore` |
| 1076-1305 | protocole de commit (slice 041) | `SemanticIndex+Encoding.swift` (transactions) + `SemanticIndexStore` (SQL) |

**Décision** : `SemanticIndex` garde chaque `pool.write`/`pool.read` (frontière de transaction et `requireOpen`) ; l'unité de stockage reçoit la connexion `Database` et ne connaît ni le pool ni le cycle de vie. Les décisions du protocole de commit (comparaison de séquence, d'époque, de liaison) restent dans `SemanticIndex+Encoding.swift`, à l'intérieur de la même transaction (FR-006).

`pool` passe de `private` à interne (module) pour les extensions dans d'autres fichiers ; `SemanticIndex` reste `@unchecked Sendable`, sans nouvel état.

## 2. Surface publique

Déclarations `public` relevées avant le refactor avec la commande de `quickstart.md` (tous les fichiers `SemanticIndex*.swift`) ; comparées après. Les méthodes statiques publiques (`open`, `create`, `openOrCreate`, `openOrCreateWhileOpeningAdmissionHeld`, `erase`, `quarantineCorruptSemanticFile`) deviennent des relais d'une ligne. Les statiques internes (`openWhileOpeningAdmissionHeld`, `createWhileOpeningAdmissionHeld`, `refusalReason(forOpenError:)`) ne sont utilisées que dans le fichier : elles passent dans le cycle de vie.

## 3. Ouvertures concurrentes d'un index neuf

`withExclusiveInitialFileBootstrap` sérialise la création physique, mais teste l'existence du fichier **avant** l'indicateur de création en cours. La première ouverture crée le fichier en ouvrant le pool, puis migre. Pendant cette fenêtre :

- un second appelant en attente dans la boucle de création voit le fichier et exécute ses migrations en parallèle → `duplicate column name` (échec observé en 065) ;
- un second appelant de `open()` voit le fichier, lit une identité absente → refus « fichier sans identité ».

Non reproduit en 30 exécutions isolées ni sous charge : fenêtre étroite.

**Décision** :

- la boucle de création teste d'abord l'indicateur : tant qu'une autre création est en cours, elle attend ;
- `SemanticIndexPathCoordination.awaitInitialFileBootstrap(databaseURL:)` attend la fin d'une création en cours (refus `fileMutationInProgress` si une mutation exclusive commence) ; le cycle de vie l'appelle avant de tester l'existence du fichier dans `open` et `openOrCreateWhileOpeningAdmissionHeld` ;
- crochet d'essai interne `testingAfterInitialDatabasePoolOpen` (après création du pool, avant migrations, création initiale seulement) pour un test déterministe.

Alternative écartée : verrou de migration par chemin dans `init`. Il éviterait la double migration, pas le refus « sans identité » de `open()`.

## 4. Taille

Cible : `SemanticIndex.swift` < 500 lignes ; chaque nouvelle unité < 500.
