---
description: "Task list for the photo-relocation slice"
---

# Tasks: Retrouver une photo renommée ou déplacée

**Input**: Design documents from `/specs/008-photo-relocation/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/rapprochement-regles.md, contracts/rapprochements-interface.md, quickstart.md, analysis.md

**Tests**: Demandés par la spec : règles (table et listes aléatoires), migration et retour arrière, observations, renommage et déplacement réels sur dossier temporaire, non-cas (remplacement, copie, lien dur, réécriture atomique, métadonnées), gardes, interruption, explication et annulation, propositions et conflits, modèle et disposition, compatibilité des vues, démonstration.

**Organization**: une préparation (T001 à T003) et des fondations (T004 à T010) qui **ne changent aucun comportement visible**, puis les stories de la **livraison 1** (US1, US2, US3), un **POINT D'ARRÊT 1**, la **livraison 2** (US4), une finition et un **POINT D'ARRÊT 2**. Pas de branche Git, pas d'intégration continue. **Commit** : un commit local dédié à la slice, créé **après** la validation manuelle de l'utilisateur ; aucun push.

**Statut (2026-12-02)** : **livraison 1 validée manuellement par l'utilisateur (accord consigné, sans détail des scénarios) ; livraison 2 implémentée, corrigée de deux défauts (oubli 005, listes tronquées : voir « Correction après la livraison 2 ») et validée manuellement par l'utilisateur le 2026-12-02 (quatre contrôles) ; slice close, commit local unique.** Ce fichier reste le **plan d'origine** : les cases ci-dessous ne sont **pas** cochées une à une. Compte rendu réel (ce qui a été fait, regroupé, remplacé ou non fait) dans les tableaux « Compte rendu de la livraison 1 » et « Compte rendu de la livraison 2 » en fin de fichier et dans `verification.md`, qui fait foi.

**Périmètre corrigé après la revue de l'utilisateur** : reconnaissance automatique **limitée à APFS** (HFS+ et autres : pas d'automatisme) ; photo qui disparaît ou est remplacée au même chemin = **mise à part** (conservée, non appliquée) ; garde de dossier suspect = **heuristique**, jamais un substitut des contrôles de découverte complète ; annulation qui **refuse** plutôt qu'écraser un changement ultérieur.

**Périmètre rappelé** : un rapprochement dans **une** bibliothèque ; preuve forte = identifiant de fichier du volume + taille + date à la nanoseconde (**APFS seulement** en L1, après vérification sur fichiers temporaires) ; départs non résolus sans perte ; gardes de volume et de dossier suspect ; **aucune empreinte, aucune lecture de contenu** ; propositions et conflits en livraison 2 ; **rien n'est écrit dans les dossiers de photos** ; aucune refonte.

**Limites déclarées** : un seul système de fichiers observé (APFS) ; HFS+, exFAT, réseau, iCloud : **non vérifiés** et **sans rapprochement automatique** ; remplacement au **même chemin** : détecté **seulement** si l'identifiant change (alors mise à part) ; **même identifiant, contenu changé : non détectable** ; liens durs : jamais de rapprochement ; anciennes données : référence **tardive**, aucune certification rétroactive ; entre bibliothèques, doublons, métadonnées modifiées : slices suivantes ; performance **non promise** (mesure T009).

## Format: `[ID] [P?] [Story] Description`

- **[P]** : fichier distinct, sans dépendance envers une tâche inachevée de la même phase
- **[Story]** : user story concernée
- Une tâche qui implémente une règle cite `contracts/rapprochement-regles.md` (R0 à R11) ; une tâche qui implémente un champ cite `data-model.md`

## Phase 1: Préparation (aucun code de production)

**Purpose**: données de test, essai de système rejouable et **filet de sécurité** avant de toucher à la découverte.

- [ ] T001 [P] Écrire `Tests/Support/RelocationFixtures.swift` : une bibliothèque temporaire de 20 photos synthétiques (images minuscules par `TemporaryLibrary`, **aucune vraie image**) avec des décisions (retenue, écartée, à revoir) et des appartenances (collection manuelle) posées sur des photos nommées ; les **opérations de fichiers** nommées de `research.md`, section 3 (`rename`, `move`, `renameFolder`, `swapNames`, `chain`, `copyKeepingDates`, `copyThenDeleteOriginal`, `hardLink`, `atomicRewrite`, `replaceAtSamePath`, `deleteThenRecreate`, `rewriteMetadataOnly`) ; `FakeFileObserver` (aucun identifiant, identifiant forcé, volume différent, lien dur, erreur de `stat`) conforme à `FileObserving` **dès que T008 le définit** (T001 écrit d'abord l'API de test sans dépendre de la production, puis T008 la branche). Aucune opération n'agit hors du dossier temporaire du test.
- [ ] T002 Écrire `Tests/CullingMediaTests/FileIdentityProbeTests.swift` : l'essai de `research.md`, section 3, **rejouable** sur un dossier temporaire (renommage et déplacement gardent l'identifiant ; copie en change et garde la date ; lien dur partage l'identifiant ; réécriture atomique en change ; supprimer puis créer donne un identifiant **non réutilisé** ; un `stat` par fichier). **Si une ligne ne tient pas sur la machine d'essai, le test le dit et la ligne correspondante de `research.md` est corrigée avant tout code.** Le nom du test et son message disent : **constats d'un système, pas des garanties**. **Vérifications d'inventaire**, consignées dans `verification.md` : (a) aucun test existant ne retire plus de la moitié d'une bibliothèque de vingt photos ou plus (garde de dossier suspect, `research.md`, section 8) ; (b) `DiscoveryTests.testRelaunchDiscoversNewFilesAndRemovesVanishedOnesKeepingIdentifiers` ne renomme pas ; (c) aucune assertion existante ne compare `DiscoveryOutcome.completed(found:removed:)` d'une façon qui casserait avec un champ de plus à valeur par défaut.
- [ ] T003 Écrire `Tests/CullingMediaTests/RelocationBaselineTests.swift` : **tests de caractérisation du code actuel**, sans toucher à la production : découverte annulée (lignes déjà écrites conservées, rien supprimé) ; `hadErrors` (rien supprimé) ; bibliothèque `missing` (rien supprimé) ; décisions orphelines inertes et invisibles ; membres orphelins « introuvables » et `forgetMissingMembers` ; `volume_uuid` stocké et jamais lu ; dossier présent mais vide : **les lignes sont supprimées** (le trou que T023 refermera, consigné comme **comportement actuel**, pas comme souhaité). **Ils doivent passer au vert sur le code actuel, sans le modifier.** **Aucune tâche de production ne commence avant leur passage au vert.**

**Checkpoint** : `swift test --filter 'FileIdentityProbeTests|RelocationBaselineTests'` vert sur le code inchangé. Sinon, c'est le test (ou la ligne de `research.md`) qui est faux, pas la production.

---

## Phase 2: Foundational (règles pures, migration, observations)

**Purpose**: tout ce dont les stories dépendent, **sans changer un comportement visible**.

### Tests (d'abord ; ils échouent avant l'implémentation)

- [ ] T004 [P] Écrire `Tests/CullingCoreTests/RelocationRulesTests.swift` : **chaque ligne** de la table de `contracts/rapprochement-regles.md`, section 2 (L1 et L2), les listes aléatoires à **graine fixe** (ordre des entrées sans effet ; un candidat n'est jamais utilisé deux fois ; jamais `.automatic` sans preuve forte ; échange de deux noms résolu par l'identifiant ; lien dur ambigu ; un candidat de preuve forte d'un autre départ jamais proposé), `Observation.usableFileNo` (liste fermée APFS/HFS+, un seul lien, même `st_dev`, volume connu ; `other` et `st_nlink > 1` inutilisables), les textes d'explication de la section 5 (aucun des mots interdits : « identique » seul, « reconnue », « fusionnée », « à coup sûr », « même image »).
- [ ] T005 [P] Écrire `Tests/CullingCoreTests/RelocationCatalogTests.swift` (schéma seulement dans cette tâche) : migrations `v1` à `v6` **identiques** (colonnes et index, comparés à une copie de leur description) ; `v7-relocation` crée **exactement** trois tables et leurs index, **aucun `ALTER`**, aucune table existante modifiée ; contraintes (`UNIQUE(photo_id) WHERE state='open'`, `CHECK` d'utilisabilité, clé étrangère en cascade de `src_file_obs` seulement) ; **retour arrière** de `research.md`, section 9 **sur un catalogue temporaire** : `VACUUM INTO` avant, puis la procédure de retour, puis les décisions, appartenances et identifiants **intacts** ; relancement d'un catalogue déjà en `v7`.

### Implementation

- [ ] T006 Écrire `Sources/CullingCore/Relocation.swift` (pur : pas de GRDB, pas de disque) : `FSKind`, `Observation` (`usableFileNo`), `Departure`, `Candidate`, `Evidence`, `Verdict` (raisons), `RelocationRules.match(departures:candidates:vetoes:)`, la fabrique du relevé JSON v1 et sa lecture **tolérante** à une version inconnue. T004 passe.
- [ ] T007 Écrire `Sources/CullingCore/CatalogRelocation.swift` (partie schéma et accès simples) et **enregistrer** `v7-relocation` dans `Catalog.swift` : les trois tables et index de `data-model.md` ; lecture et écriture d'une observation ; recherche indexée par identifiant de fichier et par (taille, date). **Aucune** logique de rapprochement. T005 passe.
- [ ] T008 Écrire `Sources/CullingMedia/FileObserver.swift` (`FileObserving`, `SystemFileObserver` : `stat`, `statfs`, `volumeUUIDStringKey`) ; faire écrire à `LibraryDiscovery` les observations **avec chaque lot** (`upsertPhotos(_:inLibrary:observations:)`, paramètre par défaut **vide**, même transaction que le lot ; ligne non réécrite si inchangée ; base `baseline` pour une photo déjà connue sans observation, `observed` pour une nouvelle) ; **aucun rapprochement, aucune garde, aucun changement de comportement**. Brancher `FakeFileObserver` de T001.
- [ ] T009 [P] **Mesure** (aucune assertion de temps dans la suite) : `Tests/CullingCoreTests/RelocationMeasureTests.swift`, 50 000 photos synthétiques en mémoire et dans un catalogue temporaire (`ContinuousClock`) : surcoût de l'écriture des observations d'un lot ; recherche de 1 000 départs parmi 50 000 photos par `RelocationRules.match`. Les durées sont **affichées** et consignées dans `verification.md` avec leurs conditions (machine, disque, catalogue temporaire). Le test n'asserte que la **justesse**. Si l'écriture des observations ralentit la découverte de plus de 20 % : consigner et décider du repli (écriture seulement du changement) **avant** T013.
- [ ] T010 [P] Écrire `Tests/CullingMediaTests/RelocationObservationTests.swift` : une observation par fichier et par lot ; **non réécrite** sans changement (compteur de lignes modifiées) ; `baseline` puis `observed` ; lien dur et sous-montage simulés → identifiant inutilisable ; volume sans identifiant (observateur de test) ; erreur de `stat` sur un fichier → pas d'observation, pas d'échec de la découverte ; annulation en cours de parcours conserve les observations des lots écrits ; **empreinte du dossier inchangée** (I6).

**Checkpoint (SC-005)** : `swift test` complet. **Toutes** les assertions existantes passent **sans modification** : `git diff --stat -- Tests/` ne montre que des fichiers **ajoutés**. Si un test existant doit changer à ce stade : **s'arrêter**, consigner dans `verification.md`, présenter à l'utilisateur.

---

## Phase 3: User Story 1 - Mes décisions et mes collections suivent une photo renommée ou déplacée (Priority: P1) 🎯 MVP

**Goal**: renommer ou déplacer un fichier (ou un dossier) dans la bibliothèque, actualiser, et retrouver ses décisions et ses collections sur la même photo, **sans** attribution à une autre image.

**Independent Test**: dossier temporaire de 20 photos décidées ; `rename`, `move`, `renameFolder`, `swapNames`, `chain` ; découverte ; décisions et appartenances sur les mêmes photos, nombres et périodes cohérents.

### Tests for User Story 1 (d'abord)

- [ ] T011 [P] [US1] Écrire `Tests/CullingMediaTests/RelocationDiscoveryTests.swift` (partie rapprochement) : renommage ; déplacement vers un sous-dossier ; dossier renommé de 100 fichiers ; échange de deux noms (chaque décision suit **son** fichier) ; chaîne `A→B, B→C` en une actualisation ; sortie puis retour au même chemin (même fichier) ; **R0** (photo sans donnée renommée : nouvelle photo, aucune ligne `cull_relocation`) ; I1, I2 (aucun `flag`, `updated_at`, `added_at`, `collection_id` modifié ; copies de contexte mises à jour), I3, I4, I5, I7 (cas adverses : identifiant jamais réutilisé) ; mots-clés relus pour 6b ; **non-cas** : `replaceAtSamePath` (rien d'hérité de plus qu'aujourd'hui : limite conservée et documentée), `deleteThenRecreate` (aucun rapprochement), `copyKeepingDates` (original conservé : copie = nouvelle photo), `copyThenDeleteOriginal` (**non résolu** en L1), `hardLink`, `atomicRewrite` (même chemin : pas un départ), `rewriteMetadataOnly` avec renommage (non résolu) ; volume **sans** identifiant : ancien comportement (non résolu).
- [ ] T012 [P] [US1] Écrire `Tests/MediaHubCullingTests/RelocationModelTests.swift` (partie US1) : après actualisation, les compteurs de décisions, l'arbre des périodes, les filtres de mots-clés, les collections intelligentes et manuelles, les personnes et la sélection restent **cohérents** après un déplacement ; l'avis de la section 1 du contrat d'interface ; la photo sélectionnée dont le fichier est renommé **reste sélectionnée**.

### Implementation for User Story 1

- [ ] T013 [US1] Dans `CatalogRelocation.swift` : `reconcileAfterCompleteDiscovery(library:seen:observations:at:)`, transaction de `data-model.md`, « Algorithme » (étapes 1 à 8, **livraison 1** : verdicts `.automatic` appliqués, `.unresolved` et `.proposed` laissés ouverts **sans** proposition visible) ; mise à jour des copies de contexte ; ligne `applied` avec relevé JSON ; résumé (retrouvées, en attente, supprimées). **Une** transaction ; échec simulé : tout ou rien (R7).
- [ ] T014 [US1] Dans `Discovery.swift` : à la fin d'une découverte **complète**, appeler `reconcileAfterCompleteDiscovery` **à la place** de `removePhotos` ; `DiscoveryOutcome.completed` reçoit un champ de plus à **valeur par défaut** (comme `notReread` du `KeywordIndexer`). `removePhotos` reste (tests existants, étape 2).
- [ ] T015 [US1] **Évoluer** `DecisionDiscoveryTests.testRenamedAndMovedFilesBecomeNewPhotosWithoutDecisionAndOldDecisionStaysInert` comme en `research.md`, section 10 : deux variantes (identifiant utilisable : la photo suit ; observateur de test sans identifiant : **mêmes assertions que l'ancien test**). **Aucun autre test existant n'est modifié** ; `testDecidedPhotoThatDisappears…` et `testReplacedInPlace…` servent de gardes. Consigner l'évolution dans `verification.md`.
- [ ] T016 [US1] Dans `MediaHubCullingApp.swift` : conserver le **résumé** de la dernière découverte de la bibliothèque affichée, publier l'**avis** (textes du contrat d'interface, section 2) ; l'avis disparaît à la découverte suivante ou à sa fermeture. **Aucune** nouvelle vue (`ViewScope` inchangé). T011 et T012 passent.

**Checkpoint** : US1 démontrable sur le dossier temporaire ; `swift test` complet vert ; seul le test de T015 a évolué.

---

## Phase 4: User Story 2 - Je comprends ce qui a été rapproché et je peux le défaire (Priority: P2)

**Goal**: voir **pourquoi** une photo a été rapprochée et défaire en une action.

**Independent Test**: après T011, ouvrir la liste, lire l'explication, défaire ; la photo redevient non résolue, le fichier une nouvelle photo, la paire est en veto.

### Tests for User Story 2

- [ ] T017 [P] [US2] Écrire dans `RelocationCatalogTests.swift` (partie comportement) les tests de `undoRelocation` : effets 1 à 4 de `data-model.md`, « Défaire » ; données **postérieures** au rapprochement suivent le fichier, le reste reste avec la photo partie ; refus propre si la photo a bougé depuis ; veto créé et respecté à l'actualisation suivante ; **M13 et M14** détectables ; **retour arrière de la migration après des rapprochements** (identifiants et données intacts).
- [ ] T018 [P] [US2] Écrire `Tests/CullingCoreTests/RelocationExplanationTests.swift` : chaque texte de la section 5 du contrat de règles, calculé depuis le relevé ; observation `baseline` : la phrase de limite y est ; version de relevé inconnue : texte neutre, aucune erreur, aucune suppression.
- [ ] T019 [P] [US2] Écrire `Tests/MediaHubCullingTests/RelocationUndoModelTests.swift` : ouvrir la feuille, lire une ligne, défaire, la grille et les compteurs suivent ; le clavier revient à la grille à la fermeture ; la sélection est conservée ; **aucune action n'est préselectionnée**.
- [ ] T020 [P] [US2] Écrire `Tests/MediaHubCullingTests/RelocationLayoutTests.swift` : feuille à la largeur minimale, 60 lignes, chemins longs coupés au milieu, VoiceOver : libellés **présents** (non vérifiés à l'oreille), la ligne de la barre latérale n'ajoute rien à l'arbre des périodes.

### Implementation for User Story 2

- [ ] T021 [US2] Dans `CatalogRelocation.swift` : `undoRelocation(id:)`, liste des rapprochements `applied` (récents d'abord, bornée à 200), observation du catalogue pour les listes. Dans `Relocation.swift` ou `RelocationSheet.swift` : `RelocationText` (textes **purs**).
- [ ] T022 [US2] Écrire `Sources/MediaHubCulling/RelocationSheet.swift` (feuille « Rapprochements », section « Retrouvées ») ; ligne conditionnelle « Rapprochements » dans `LibraryWindow.swift` sous la bibliothèque **affichée** ; actions du modèle (ouvrir, fermer, défaire). T017 à T020 passent.

**Checkpoint** : US1 et US2 verts ensemble ; la feuille ne s'affiche que s'il y a quelque chose.

---

## Phase 5: User Story 3 - Rien n'est perdu ni attribué à tort quand le dossier, le volume ou la découverte sont douteux (Priority: P3)

**Goal**: aucune suppression, aucun départ, aucun rapprochement après une découverte incomplète, un autre volume ou un dossier vidé.

**Independent Test**: les cas de la matrice de gardes ; le catalogue est **identique** avant et après (I8).

### Tests for User Story 3

- [ ] T023 [P] [US3] Écrire `Tests/CullingMediaTests/RelocationGuardTests.swift` : dossier absent (`missing`), inaccessible, sous-dossier illisible (`hadErrors`), annulation en cours, **arrêt avant la transaction finale**, **échec dans la transaction** (provoqué par une contrainte simulée) : `src_asset` (hors lots écrits), `cull_decision`, `cull_member`, `cull_relocation`, `cull_relocation_veto` **identiques** (I8) ; **volume différent** (observateur de test) : non destructif, avis, `useVolume` met l'identité à jour puis la découverte suivante agit ; identité **inconnue** d'un côté : comportement actuel ; **dossier vide**, **< 50 % de ≥ 20 photos** : non destructif, avis ; **19 photos, 5 vues** : le seuil ne s'applique pas ; `forceRemoval` : retire ; la découverte suivante qui revoit les fichiers **remet tout en ordre** ; **M08 et M09** détectables. **Mise à jour du comportement documenté en T003** : le test de caractérisation « dossier vide supprime les lignes » (écrit en T003, **pas** un test antérieur à la slice) est **remplacé par sa version gardée** (changement **voulu**, consigné dans `verification.md` et `analysis.md`).
- [ ] T024 [P] [US3] Écrire dans `RelocationModelTests.swift` (partie US3) : les avis (« Le dossier semble vide ou très différent. Rien n'a été retiré. », « Ce n'est pas le même disque… ») ; « Utiliser ce volume » et « Retirer quand même » **demandent confirmation** et ne sont jamais le choix par défaut ; aucun effet pendant une découverte en cours.

### Implementation for User Story 3

- [ ] T025 [US3] Dans `Discovery.swift` : garde de **volume** (relecture de `rootIdentity`, comparaison à `src_root.volume_uuid`) et garde de **dossier suspect** (seuils de `research.md`, section 8, D4) **avant** `reconcileAfterCompleteDiscovery` ; dans `CatalogRelocation.swift` : `useVolume(libraryID:)`, `forceRemoval(libraryID:)`. T023 et T024 passent.
- [ ] T026 [US3] Dans `MediaHubCullingApp.swift` et `RelocationSheet.swift` : avis et gestes « Utiliser ce volume » et « Retirer quand même » (confirmation, libellés du contrat d'interface).

**Checkpoint livraison 1** : US1, US2, US3 verts ; `swift test` complet vert ; **un seul** test antérieur à la slice a évolué (T015) ; le test de caractérisation de T003 a été remplacé par sa version gardée (T023).

---

## Point d'arrêt 1 : livraison 1 présentée à l'utilisateur

- [ ] T027 **S'arrêter.** `swift build` et `swift test` complets ; démonstration (T031 en partie : `--relocation` et `--relocation-move`) sur un **dossier temporaire** ; **trois contrôles manuels** proposés à l'utilisateur (renommer et déplacer puis actualiser ; expliquer et défaire ; dossier renommé ou absent puis actualiser). Présenter : ce qui est vérifié par test, ce qui est mesuré, ce qui ne l'est **pas** (VoiceOver, HFS+, exFAT, réseau, volume réel démonté), les limites. **Ne pas commencer la livraison 2 sans la validation écrite de l'utilisateur.**

---

## Phase 6: User Story 4 - Les cas plausibles me sont proposés, jamais appliqués seuls (Priority: P4, livraison 2)

**Goal**: sur un volume sans identifiant fiable, ou après une copie avec dates conservées, l'application **propose** ; l'utilisateur confirme, refuse ou choisit.

**Independent Test**: `copyThenDeleteOriginal` et un observateur de test sans identifiant ; la proposition apparaît, rien n'est appliqué ; confirmer rapproche ; refuser mémorise le veto.

### Tests for User Story 4

- [ ] T028 [P] [US4] Écrire `Tests/CullingMediaTests/RelocationProposalTests.swift` et `RelocationConflictTests` (même fichier) : propositions de la table L2 (taille et date, retour au même chemin, **tous les candidats** si ambigu) ; **jamais appliquées seules** (M07) ; confirmation (mode `confirmed`, explication) ; **veto** (la paire ne revient pas ; un autre candidat peut) ; ambiguïté : l'utilisateur choisit **un** candidat, les autres restent ; **conflit** (R8) : décisions différentes, **aucune écrasée sans choix** (M16), appartenances en union sans doublon, `displaced_*` rempli, **défaire** restitue ; départ plus ancien (6b) confirmé après plusieurs actualisations ; **départ oublié** : ne revient pas, la décision n'est pas supprimée ; **les deux tests existants `testDecidedPhotoThatDisappearsKeepsItsDecision…` et `testReplacedInPlaceKeepsTheDecision…` passent toujours sans modification** (une proposition « retour au même chemin » n'applique rien : le fichier recréé n'hérite de rien tant que l'utilisateur ne confirme pas).
- [ ] T029 [P] [US4] Écrire `Tests/MediaHubCullingTests/RelocationProposalModelTests.swift` : section « À rapprocher », ligne avec ses candidats, **aucune ligne préselectionnée**, confirmer, refuser, oublier, choisir en conflit ; texte de proposition de la section 5 ; la sélection de la grille est conservée ; l'invite de « Oublier les photos introuvables » (005) **mentionne** les départs en attente (D6) sans changer son comportement.

### Implementation for User Story 4

- [ ] T030 [US4] Dans `CatalogRelocation.swift` : propositions (verdicts `.proposed` rendus visibles), `confirmRelocation(departure:candidate:resolution:)`, `dismissProposal` (veto), `forgetDeparture`, résolution de conflit ; dans `RelocationSheet.swift` : section « À rapprocher » ; dans `MediaHubCullingApp.swift` : actions. **Aucune** application automatique d'un verdict `.proposed`. T028 et T029 passent.

**Checkpoint livraison 2** : US1 à US4 verts ; `swift test` complet vert.

---

## Phase 7: Polish et finition

- [ ] T031 [P] Dans `Scripts/demo-library.sh` : `--relocation [dossier]` (20 photos synthétiques, marqueur `.culling-demo-fixtures`) et `--relocation-move [dossier] rangement|copie|remplacement` (applique **une seule fois par étape** des opérations nommées par `RelocationFixtureExportTests`, comme `--vanish` pour ses fichiers nommés ; `rangement` : renommer, déplacer, échanger deux noms ; `copie` : copie avec dates conservées puis suppression de l'original ; `remplacement` : une autre image au même chemin) ; refus sans marqueur, d'un lien symbolique, hors des répertoires temporaires ; **aucun `rm -rf`**, aucune écriture hors du dossier de démonstration. `Tests/CullingMediaTests/RelocationDemoFixturesTests.swift` : refus sans marqueur, application unique, le script ne contient ni `rm -r` ni chemin réel.
- [ ] T032 **Mutations** : les seize de `contracts/rapprochement-regles.md`, section 6, sur une **copie** du dépôt, restauration contrôlée par SHA-256 ; chaque mutation doit faire échouer au moins un test ; sinon **ajouter le test**, pas retirer la mutation. Résultat consigné dans `verification.md`.
- [ ] T033 [P] Mettre à jour `Tests/README.md` (nouveaux fichiers, **ce qui est vérifié, mesuré, manuel**), `docs/README.md`, `README.md` et `specs/README.md` (ligne 8) : état **réel** (livrée en L1 ou L2, selon la validation), limites, **non vérifié**.
- [ ] T034 Écrire `specs/008-photo-relocation/verification.md` : tests, mutations, mesures (T009) **avec leurs conditions**, évolution du test existant (T015) et remplacement du test de caractérisation (T023), inventaire de T002, limites (un seul système de fichiers, VoiceOver, volume réel démonté **non essayés**), contrôles manuels **à faire** par l'utilisateur.
- [ ] T035 `swift build` et `swift test` complets ; **copie isolée** de l'application construite **hors** de `/Applications` et **non lancée** ; `git status` : rien qui ne soit pas du code, des tests, des scripts ou de la documentation de la slice (aucun catalogue, cache, bibliothèque, image). **POINT D'ARRÊT 2** : présenter à l'utilisateur, **les cinq contrôles manuels** de `quickstart.md`, et **attendre**.
- [ ] T036 **Après** validation écrite de l'utilisateur seulement : consigner ses contrôles (sans rien ajouter qu'il n'a pas dit), statuts des documents, écart avec `docs/02-architecture.md` (identité et empreintes : sous-ensemble livré), **un commit local dédié**, **aucun push**.

---

## Dependencies & Execution Order

- **Phase 1** : T001, T002 en parallèle ; **T003 avant tout code**.
- **Phase 2** : T004, T005 (tests) avant T006, T007 ; T008 après T007 ; T009 et T010 après T008. **Checkpoint SC-005** avant la phase 3.
- **US1** après le checkpoint ; **US2** après T013 ; **US3** après T013 ; US2 et US3 sont indépendantes entre elles.
- **Point d'arrêt 1** après US1, US2, US3. **US4** seulement après la validation de l'utilisateur.
- **Finition** après US4 (ou après le point d'arrêt 1 si l'utilisateur décide de **livrer L1 seule** : T031, T032 sans les mutations M07 et M16, T033 à T036).

## Parallel Opportunities

T001 ‖ T002 ; T004 ‖ T005 ; T009 ‖ T010 ; T011 ‖ T012 ; T017 à T020 ; T023 ‖ T024 ; T028 ‖ T029 ; T031 ‖ T033.

## Implementation Strategy

**MVP** : phases 1 et 2, puis **US1**. **Livrer L1** : + US2, US3, point d'arrêt 1. **L2** seulement sur décision. À aucun moment : empreinte, lecture de contenu, écriture dans un dossier de photos, rapprochement d'un orphelin antérieur à la 008, refonte de l'identité.

## Notes

- Toute tâche qui ferait échouer une assertion existante **hors** de la liste fermée (`research.md`, section 10 ; T015) **arrête** le travail et se consigne dans `verification.md`.
- Les mesures (T009) ne deviennent **jamais** des assertions.
- Rien n'est écrit dans les dossiers de photos : les tests le prouvent par l'empreinte de dossier (I6).

## Compte rendu de la livraison 1 (2026-12-02)

| Tâches du plan | Réalisé | Écart avec le plan |
|---|---|---|
| T001 fixtures | `Tests/Support/RelocationFixtures.swift`, `FileObserverFakes.swift` | Opérations réduites à celles utilisées (`tidy`, `replace`, `populate`) ; les autres opérations de fichiers sont dans `RelocationDiscoveryTests` |
| T002 essai du système | constats de `research.md` §3 ; cas réels de `RelocationDiscoveryTests` (sautés si le dossier temporaire n'est pas APFS) | Pas de `FileIdentityProbeTests` séparé |
| T003 caractérisation | **non écrite** comme suite séparée | Non écrite ; remplacée par la liste réelle des **9 fichiers existants modifiés** (`verification.md`) : 6 attentes de schéma, 3 suites de comportement qui tournent avec un observateur sans identifiant (assertions inchangées) |
| T004, T005, T006, T007 | `RelocationRulesTests` (15), `RelocationCatalogTests` (11), `Relocation.swift`, `CatalogRelocation.swift`, `v7-relocation` | Migration depuis un catalogue précédent, échec en cours de migration, relecture par la version précédente (migrateur v1–v6) |
| T008, T010 | `FileObserver.swift`, `upsertPhotos(…observations:)`, `RelocationDiscoveryTests` (29) | Un seul lot de tests de découverte pour observations, rapprochement et gardes |
| T009 mesure | `RelocationMeasureTests` | Mesure faite ; critère « +20 % de la découverte » **non évaluable** (le parcours de dossier n'est pas mesuré) |
| T011 à T016 (US1) | fait | Échange de noms via R13 + rapprochement par l'identifiant |
| T017 à T022 (US2) | `undoRelocation`, feuille, `RelocationText`, `RelocationModelTests` (7) | Pas de `RelocationExplanationTests`, `RelocationLayoutTests` ni `RelocationUndoModelTests` séparés ; **disposition de la feuille non testée en géométrie** |
| T023 à T026 (US3) | gardes de lecture incomplète, de volume, de dossier suspect ; « Utiliser ce volume », « Retirer quand même » | Garde de lecture incomplète ajoutée comme avis |
| T027 point d'arrêt 1 | **atteint ; livraison 1 validée par l'utilisateur le 2026-12-02 (sans détail consigné)** | Les contrôles manuels sont ceux de `quickstart.md` (4, sans L2) |
| T028 à T030 (US4) | faites en livraison 2 | voir le compte rendu de la livraison 2 |
| T031 démonstration | `--relocation`, `--relocation-move rangement\|remplacement`, `RelocationFixtureExportTests` | Pas d'étape `copie` (L2) ; pas de `RelocationDemoFixturesTests` séparé |
| T032 mutations | rejouées sur le dépôt, restauration vérifiée par SHA-256 | Voir `verification.md` (liste réelle, non celle du contrat d'origine) |
| T033, T034 | `verification.md`, README mis à jour | — |
| T035, T036 | build et tests faits ; validation manuelle de la livraison 2 par l'utilisateur le 2026-12-02 ; **commit local unique de la slice à la clôture, aucun push, aucune copie installée** | Clôture le 2026-12-02 (`verification.md`, section 16) |

## Compte rendu de la livraison 2 (2026-12-02)

| Tâches du plan | Réalisé | Écart avec le plan |
|---|---|---|
| T028 propositions, conflits | `RelocationProposalRulesTests` (17, logique pure), `RelocationProposalDiscoveryTests` (26, catalogue et vraie découverte du dossier temporaire) | Pas de fichiers `RelocationProposalTests` / `RelocationConflictTests` séparés ; **« départ oublié » non testé : « Oublier » un départ n'est pas écrit** |
| T029 modèle | `RelocationProposalModelTests` (12) : section « À rapprocher », rien de présélectionné, confirmer, refuser, choix exigé en conflit, recherche, textes, sélection de la grille conservée | **L'invite « Oublier les photos introuvables » (005) ne mentionne PAS les départs en attente** (D6 de `research.md` : **non réalisé**, comportement 005 inchangé) |
| T030 implémentation | `RelocationProposals.swift`, `CatalogRelocationProposals.swift`, `RelocationProposalViews.swift`, évolutions de `CatalogRelocation.swift`, `Relocation.swift`, `RelocationSheet.swift`, `LibraryWindow.swift`, `MediaHubCullingApp.swift` | **Aucune migration** (propositions calculées à la demande, jamais stockées ; contexte de conflit dans la preuve JSON déjà existante) ; pas de `dismissProposal` séparé : le refus est un veto ; pas de `forgetDeparture` |
| T031 démonstration | étapes `copie` et `retouche` de `Scripts/demo-library.sh --relocation-move`, `RelocationFixtureExportTests` | Pas de `RelocationDemoFixturesTests` séparé |
| T032 mutations | **31 mutations de la livraison 2** (rapprochement, conflit, refus, annulation, recherche, garde du modèle), une par une, restauration vérifiée par SHA-256 ; **toutes détectées** après ajout de trois tests pour les trois premières survivantes | Liste réelle dans `verification.md`, non celle du contrat d'origine |
| T033, T034 | `verification.md`, `Tests/README.md`, `README.md`, `docs/README.md`, `specs/README.md` mis à jour | — |
| T035 | `swift build` et `swift test` complets verts (817 tests, 10 sautés, avant la correction ci-dessous ; **830** après) ; copie isolée reconstruite dans `.build/app/` (**non lancée**, rien dans `/Applications`) | — |
| T036 | **non fait** : attend la validation finale de la livraison 2 | Commit unique de la slice ensuite, aucun push |

## Correction après la livraison 2, avant l'essai final (2026-12-02)

Deux **défauts** (non des réserves acceptées), relevés après la livraison 2 et corrigés sans migration ni changement de périmètre : (1) « Oublier » (005) pouvait retirer silencieusement les collections d'une photo mise à part en attente de rapprochement (**D6**, jusque-là « non réalisé ») ; (2) listes et compteurs plafonnés sans le dire (200 entrées, 40 résultats), entrées anciennes masquées durablement.

| Correction | Réalisé |
|---|---|
| Oubli protégé (FR-026) | garde dans `forgetMissingMembers` ; `awaitsRelocation`, `awaitingRelocationCount`, `forgettableCount` ; bouton grisé avec raison écrite |
| Listes par pages (FR-027) | totaux par `COUNT`, « n affichés sur N », « Afficher davantage » (historique, mises à part, propositions, candidats, recherche), barre latérale sur les totaux |
| Tests | `RelocationLimitsCatalogTests` (8), `RelocationLimitsModelTests` (5) ; **un test de la 005 modifié volontairement** (règle d'oubli changée) |
| Vérification | **830 tests**, 0 échec, 10 sautés ; **24 mutations sur 24 détectées** ; sources contrôlées par SHA-256 ; copie `.build/app-test/MediaHubCulling.app` (`com.mediahub.MediaHubCulling.test`) reconstruite, non lancée |

Détail, incident de campagne et limites : `verification.md`, section 15. Contrôles manuels de l'essai final : **faits et réussis par l'utilisateur le 2026-12-02** (`quickstart.md`, `verification.md`). Commit unique de la slice à la clôture, **aucun push**.
