# Mesures : protocole et critères (définis avant l'implémentation)

**Date** : 2026-12-02. **Statut** : protocole et critères **écrits, rien n'est mesuré**. Aucune mesure lourde n'a été lancée pendant cette préparation. Les durées de [docs/04-analyze-architecture.md](../../docs/04-analyze-architecture.md) (état `58c0952`, une machine, catalogue seul) servent de **motivation**, jamais de référence ni de preuve : l'état « avant » est **remesuré** sur `9c7918e` avec ce protocole.

## 1. Principes

- **Données synthétiques et temporaires** uniquement : catalogue et dossiers créés par le harnais dans le répertoire temporaire, supprimés ensuite **par chemin exact**. Aucune bibliothèque réelle, aucune image réelle, aucun catalogue de l'application installée, aucune installation.
- **Sur demande** : variable `CULLING_PERF_MEASURE=1` (sinon test **sauté** avec un message). **Aucune assertion de durée** dans la suite ordinaire : les critères ci-dessous sont évalués **à la lecture des résultats**, pas par `XCTAssert` sur le temps. Les **comptes** (transactions, publications, écritures) peuvent, eux, être assertés dans les tests ordinaires (plan.md).
- **Même harnais avant et après** : le harnais n'utilise que l'API publique qui **existe déjà** à `9c7918e` (`LibraryDiscovery`, `KeywordIndexer`, `Catalog.upsertPhotos`, `PhotoGridView.apply`, `AppModel`). Il est écrit **en premier** (T004), lancé **sur `9c7918e`** (avant), puis relancé tel quel (après). Si une signature de production change, c'est un défaut de la slice : les paramètres nouveaux sont ajoutés **à la suite**, avec valeur par défaut.
- **Pas de compteur ni de journal dans le code de production** (l'analyse en signalait déjà). Toute instrumentation passe par des observateurs de transaction, des abonnements et des horloges **côté test**.
- **Jamais de processus d'une autre session terminé** : aucun `pkill`, aucun `killall`, aucune terminaison par nom. Le harnais ne termine que ce qu'il a lancé, par identifiant. Les suites lourdes ne tournent **pas en parallèle** avec une autre campagne.
- **Périmètre minimal annoncé avant toute campagne** (constitution, principe VI) : M-A et M-C (jeu varié) et M-D1 ; la campagne complète ajoute M-B, M-C (jeu uniforme) et M-D2. Un essai de **fumée** à 500 photos valide le harnais **sans charge** (T004).

## 2. Conditions de mesure (consignées avec chaque résultat)

| Condition | Règle |
|---|---|
| Machine | modèle, mémoire, système, secteur ou batterie ; **machine au repos** (pas de compilation, pas d'autre suite de tests, pas d'indexation en cours) |
| Build | **optimisé**, identique avant / après, avec `-enable-testing` si le harnais utilise `@testable` ; la commande exacte est **fixée par T004 après essai**, pas supposée ici |
| Disque | volume interne, répertoire temporaire du système ; **pas** de disque externe ni réseau (limite déclarée) |
| Passes | **1 passe de chauffe** écartée, puis **5 passes** ; on publie **médiane, minimum, maximum** ; un écart max/min supérieur à 25 % est **signalé** et la mesure répétée une fois |
| Cache fichiers | passes enchaînées sur les mêmes dossiers : le cache du système est **chaud** ; c'est dit |
| Commit | SHA du dépôt, indication « dossier de travail propre / modifié » |
| Données | tailles, jeu (uniforme / varié), graine fixe |

Un résultat sans ses conditions n'est **pas** consigné. Aucun seuil absolu ne vaut pour une autre machine : les critères **bloquants** sont des **comptes** ou des **rapports dans la même passe** ; les durées absolues sont **indicatives**.

## 3. Trois temps distincts

| Temps | Définition | Comment il est obtenu |
|---|---|---|
| **Catalogue** | temps passé à écrire et à relire dans SQLite (transactions, relectures des observations) | **rejeu** : écriture directe dans le catalogue des mêmes données (`upsertPhotos`, `writeKeywordRead(s)`), **observations actives** posées par le vrai `AppModel.select`, **sans** lecture de fichier ; durées de transaction par un observateur de transaction (premier changement → validation) |
| **Lecture des fichiers** | énumération, `resourceValues`, ouverture de l'image pour savoir si elle est lisible (`isReadable`), lecture des métadonnées | **boucle de fichiers seule**, sur le **même** dossier, **sans** catalogue ; pour l'indexeur : lecteur **truqué** à coût nul pour le temps de catalogue, vrai `MetadataReader` sur 2 000 images synthétiques pour le temps de lecture |
| **Interface** | temps sur le fil principal pour mettre la grille à jour | `PhotoGridView.apply(…)` mesuré sur le fil principal, avec et sans passe de mise en page |

Pour une opération complète (par exemple une vraie découverte), on publie les **trois** et **l'écart** `total − (catalogue + fichiers)` **sans l'interpréter** : les parties ne s'additionnent pas exactement (recouvrements, observations). Le coût de lecture des fichiers **n'est pas réduit** par cette slice ; il est **mesuré pour être dit**, pas pour être promis.

## 4. Scénarios

### M-A : changement de vue à 50 000 photos (temps d'interface)

- **Tailles** : 10 000, 20 000, 50 000 `Photo` synthétiques, **sans fichier ni catalogue** ; grille réelle hors écran (comme `GridScrollTests`) ; sans racine de dossier (pas de demande de vignette).
- **Sélection de départ** : 100 photos sélectionnées (principale et ancre définies) quand la transition les conserve.
- **Transitions** :
  - T1 toute la bibliothèque → **1 %** (ordre conservé) ;
  - T2 retour au tout (les photos du 1 % **restent**) ;
  - T3 toute la bibliothèque → **50 %** (une sur deux) ;
  - T4 **inversion de l'ordre** (mêmes identifiants) : doit provoquer un rechargement ;
  - T5 **100 états modifiés** à identifiants constants (mêmes places) ;
  - T6 **ajout de 500 photos** au milieu (comme la découverte).
- **Relevés** : durée de `apply` seule ; durée de `apply` + une passe de mise en page ; **sélection relevée après** (nombre, principale) ; position de défilement avant / après. Variante M-A′ (temps de modèle) : `AppModel` avec catalogue synthétique de 50 000 photos et une collection manuelle de 500 membres ; durée entre l'appel de la vue et la liste affichée mise à jour.
- **Attention** : la durée de `apply` **inclut** `reflect` et `refreshSelectionChrome` (011), coût linéaire non mesuré à ce jour (research.md, § 2).

### M-B : redécouverte inchangée à 20 000 photos (catalogue, fichiers, publications)

- **Données** : 20 000 petites images synthétiques (nom de dossier `AAAA/MM`), catalogue rempli par une première découverte **non mesurée** ; `AppModel.select` pose les observations.
- **Mesures** :
  1. **rejeu catalogue** : `upsertPhotos` des mêmes 20 000 photos selon le calendrier de lots (avant : lots de 20 constants ; après : calendrier du contrat § 3, **écrit dans le harnais**, vérifié contre le nombre de transactions de la vraie découverte) ;
  2. **boucle de fichiers seule** ;
  3. **vraie découverte** (`LibraryDiscovery.run`) ;
  4. **publications** de la liste des photos reçues par le modèle **après** la valeur initiale (abonnement sur `photos`) ;
  5. **nombre de transactions** (observateur de transaction).

### M-C : indexation au catalogue avec les observations actives

- **Photos** : 20 000 déjà découvertes, fichiers **vides** (l'indexeur ne fait que `stat` avant de lire) ; **lecteur truqué** à coût nul, résultats déterministes (graine fixe) : **pas de lecture de fichier** dans ce temps.
- **Deux jeux** :
  - **uniforme** (comme l'analyse) : le même mot-clé hiérarchique sur chaque photo ; deux collections couvrant presque toute la bibliothèque ;
  - **varié** : 300 mots-clés distincts, 1 à 5 par photo, profondeur 1 à 3 ; trois collections couvrant environ 5 %, 40 % et 95 % ; quelques personnes ; **c'est le jeu qui sert aux critères bloquants** (l'analyse note que son jeu exagère probablement le coût).
- **Observations actives** : celles que pose le vrai `AppModel.select` (**8** d'après le code, à recompter à la mesure).
- **Relevés** : durée totale de catalogue ; nombre et durée des transactions (médiane, maximum) ; **appels reçus** par chacune des observations ; **cohérence des compteurs** : à chaque appel de `progress`, `done ≤ nombre de photos réellement présentes dans src_meta` à cet instant ; état final : 20 000 lectures complètes.
- **Sous-mesure fichiers** : vrai `MetadataReader` sur 2 000 images synthétiques portant XMP ; **non extrapolée** à 20 000 (dit tel quel).

### M-D : réactivité d'une décision pendant une écriture par lots

- **M-D1** : pendant M-C (jeu varié), le fil principal pose **une décision toutes les 100 ms** par `Catalog.setDecision` (écriture synchrone, comme `AppModel.decide`), sur des photos tournantes, pendant toute l'indexation. **M-D2** : même chose pendant une **vraie découverte** de 20 000 fichiers.
- **Référence sans écriture concurrente** : 100 décisions dans les mêmes conditions, sans indexation.
- **Relevés** : durée de chaque décision (médiane, p95, maximum) ; plus longue transaction de lot ; **écart maximal entre deux passages du fil principal** (minuterie) ; nombre de décisions émises et **relues identiques** à la fin.

## 5. Critères de réussite (fixés avant l'implémentation)

**Nature** : **B** = bloquant (se compte ou se compare dans la même passe) ; **I** = indicatif (dépend de la machine, consigné, ne bloque pas).

| ID | Critère | Condition | Seuil | Nature |
|---|---|---|---|---|
| A1 | Croissance de `apply` aux transitions T1 à T3 | après ; médiane `t(50 000) / t(10 000)` | **≤ 8** (linéaire ≈ 5, quadratique ≈ 25) | B |
| A2 | Gain aux transitions T1 à T3 à 50 000 | même passe, médianes avant / après | après **≤ avant / 10** | B |
| A3 | Sélection, principale, défilement après T1 à T6 | tests (pas une durée) | exacts (plan.md) | B |
| A4 | T4 (inversion) | après | **n'échoue pas** ni ne s'arrête ; résultat identique à la liste attendue | B |
| A5 | T5 et T6 | médiane après ≤ avant × 1,10 | non-régression | B |
| A6 | `apply` à 50 000, T1, conditions de référence | machine mesurée | ≤ 250 ms | I |
| B1 | Publications de la liste après la valeur initiale (redécouverte inchangée, 20 000) | comptage | **0** | B |
| B2 | Transactions d'écriture de la découverte | 20 000 photos, premier lot 20, plafond 500 | **≤ 50** au total (44 écritures de lots attendues + réconciliation) | B |
| B3 | Durée de catalogue du rejeu, observations actives | même passe | après **≤ avant / 5** | B |
| B4 | Croissance du rejeu | après ; `t(20 000) / t(10 000)` | **≤ 3** (linéaire ≈ 2, quadratique ≈ 4) | B |
| B5 | Vraie découverte, durée totale | médiane après ≤ avant × 1,10 | non-régression | B |
| B6 | Temps de fichiers ; écart d'attribution | — | **publiés**, aucune exigence | I |
| C1 | Transactions d'indexation | 20 000 photos | ≤ `⌈20 000 / taille de lot⌉ + ⌈durée de la lecture / 0,25 s⌉` | B |
| C2 | Durée de catalogue de l'indexation | **chaque** jeu, même passe | après **≤ avant / 3** | B |
| C3 | Intégrité | fin de lecture | 20 000 photos complètes ; `progress.done` jamais supérieur aux photos validées présentes | B |
| C4 | Appels reçus par chaque observation | avant / après | **publiés**, après ≤ avant | I |
| C5 | Durée de catalogue, non-régression | médiane après ≤ avant × 1,10 | | B |
| D1 | Décisions pendant les lots | M-D1, M-D2 | **aucune perdue ni refusée**, toutes relues identiques | B |
| D2 | Attente maximale d'une décision | même passe | **≤ 2 × plus longue transaction de lot + 100 ms** (une décision attend au plus la transaction en cours, et une éventuelle suivante déjà en file) | B |
| D3 | Plus longue transaction de lot | machine mesurée | ≤ 250 ms ; sert à **choisir** les plafonds (§ 6) | I (réglage) |
| D4 | Latence d'une décision (médiane, p95, max) avant / après | — | **publiée** ; l'attente peut légitimement augmenter, **D2** est l'exigence | I |

Un critère bloquant non atteint **n'est pas** contourné en changeant son seuil : on corrige le code, ou on **demande** (décision de produit), avec les chiffres.

## 6. Règle de choix des plafonds

Candidats : plafond de découverte {500, 250, 100, 50} ; taille de lot de l'indexeur {200, 100, 50, 25}. On retient, **pour chaque réglage**, le **plus grand** candidat qui :

1. garde la plus longue transaction **≤ 250 ms** sur la machine mesurée (D3) ;
2. et reste à **moins de 20 %** du meilleur temps de catalogue mesuré parmi les candidats.

Si **même le plus petit** candidat dépasse 250 ms, ou si aucun candidat n'atteint B3 / C2, c'est un résultat **à présenter à l'utilisateur** avec les chiffres. Le plafond retenu est consigné **avec la machine et les conditions** : il est valable **pour elle**, il n'est pas présenté comme universel.

## 7. Sorties et consignation

- Lignes `PERF|scénario|taille|variante|métrique|valeur|unité` sur la sortie standard et, si `CULLING_PERF_OUTPUT` désigne un dossier temporaire **créé par la personne qui lance**, un fichier tabulé.

### Commande exacte (validée par l'essai de fumée à 500 photos, puis la campagne « avant »)

```sh
# 1. une seule compilation optimisée (tests exécutables, accès `@testable`)
swift build -c release --build-tests -Xswiftc -enable-testing
# 2. mesures (dossier de sortie facultatif : DOIT exister et être temporaire)
mkdir -p /tmp/perf-out/<nom>
CULLING_PERF_MEASURE=1 CULLING_PERF_OUTPUT=/tmp/perf-out/<nom> \
  swift test -c release -Xswiftc -enable-testing --skip-build \
  --filter "PerformanceMeasureTests|PerformanceCatalogMeasureTests"
```

Variables : `CULLING_PERF_MEASURE=1` (sinon tout est ignoré), `CULLING_PERF_WARMUPS` (1), `CULLING_PERF_PASSES` (5), `CULLING_PERF_GRID_SIZES` (10000,20000,50000), `CULLING_PERF_CATALOG_SIZE` (20000), `CULLING_PERF_READER_SAMPLE` (2000), `CULLING_PERF_ONLY` (MA, MB, MC, MD), `CULLING_PERF_BUDGET_SECONDS` (1200, aucune nouvelle passe au-delà), `CULLING_PERF_SLOW_PASS_SECONDS` (120, si la première passe d'un scénario dépasse, les suivantes ne sont pas lancées).
Essai de fumée : `CULLING_PERF_GRID_SIZES=500 CULLING_PERF_CATALOG_SIZE=500 CULLING_PERF_READER_SAMPLE=200 CULLING_PERF_PASSES=3` (37 s).
Les scénarios sont **séquentiels** (un seul processus de test) ; la compilation optimisée se lance au **premier plan** (un processus lancé en arrière-plan détaché a été interrompu avant la fin lors d'un premier essai).
- Résultats consignés **à la main** dans `measures-before.md` (sur `9c7918e`) puis `measures-after.md`, **avec** les conditions du § 2 ; ces deux fichiers n'existent **pas** encore. Les écarts **inexpliqués** entre avant et après sont **dits**, pas lissés.
- `verification.md` renvoie à ces fichiers et reprend chaque critère avec **tenu / non tenu / non mesuré**.

## 8. Ce que ces mesures ne disent pas

Bibliothèques réelles ; disques lents, externes ou réseau ; **coût de lecture des fichiers à l'échelle** (échantillon de 2 000 seulement, non extrapolé) ; mémoire (miniatures, listes de 50 000 photos en double dans la comparaison de l'observation) ; **coût de redessin de SwiftUI** (M-A mesure `apply`, pas le cycle de rendu complet) ; autres machines ; le mécanisme exact par lequel les observations ralentissent l'écrivain (déduit, non démontré).
