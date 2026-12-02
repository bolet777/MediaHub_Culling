# Implementation Plan: Retrouver une photo renommée ou déplacée

**Branch**: `008-photo-relocation` | **Date**: 2026-12-02 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification de `specs/008-photo-relocation/spec.md`

**Statut (2026-12-02)** : **plan d'origine ; livraison 1 implémentée et validée par l'utilisateur ; livraison 2 implémentée et validée par l'utilisateur le 2026-12-02 ; slice close** (écarts et résultats dans `tasks.md`, « Comptes rendus », et `verification.md`). **Écart principal de la L2 : aucune migration** (relevé JSON facultatif au lieu de colonnes `displaced_*`) ; « Oublier » un départ n'est **pas** implémenté. **Corrections après la revue** : reconnaissance automatique limitée à APFS ; photos disparues ou remplacées = « mises à part » ; garde de dossier suspect = heuristique ; annulation qui refuse plutôt qu'écraser. Aucun catalogue réel n'a été ouvert. Les défauts à relire (D1 à D6) sont dans `research.md`, section 12 ; aucune décision n'est bloquante.

## Summary

Faire **suivre à une photo ses décisions et ses appartenances** quand son fichier est renommé ou déplacé **dans sa bibliothèque**, **sans jamais les attribuer à une autre image**. Deux livraisons, séparées par un **point d'arrêt** :

- **L1 (US1, US2, US3)** : la découverte relève, pour chaque fichier, un **identifiant de fichier du volume**, la taille et la date exacte (un `stat`, aucune lecture du contenu) ; à la fin d'une découverte **complète**, les photos qui portent des données de l'utilisateur et dont le fichier a disparu sont rapprochées **automatiquement** si la **preuve forte** est établie et unique ([corrigé] **APFS seulement** ; HFS+ non vérifié donc non automatique), **journalisées, expliquées, défaisables** ; les autres sont **mises à part** (décisions et collections conservées, non appliquées) sans rien perdre ; des **gardes** s'ajoutent (lecture incomplète, volume différent, dossier suspect : heuristique).
- **L2 (US4, implémentée)** : les cas **plausibles** (taille et date égales sans identifiant utilisable, retour au même chemin) sont **proposés** ; l'utilisateur **confirme**, **refuse** (veto) ou **choisit** entre plusieurs candidats ; les **conflits** de décisions sont résolus **par son choix**.

**Pas de refonte** : `src_asset.id` reste l'identité ; trois tables sont ajoutées ; aucune table existante n'est modifiée. Empreintes, métadonnées modifiées, entre bibliothèques, doublons, orphelins historiques, index MediaHub : **slices suivantes** (`research.md`, section 7).

## Technical Context

**Language/Version**: Swift 5.9 ; **Primary Dependencies**: SwiftUI, AppKit, GRDB (existants) ; Foundation `stat`/`statfs` via `Darwin` ; **aucune dépendance nouvelle**.

**Storage**: le catalogue SQLite privé existant ; migration `v7-relocation` ; **aucun accès aux dossiers de photos** autre que `stat` et la lecture de lisibilité **déjà faite**.

**Testing**: XCTest sur dossiers et catalogues **temporaires** ; un **observateur de fichiers de test** (`FakeFileObserver`) simule un volume sans identifiant fiable (exFAT) et un volume différent ; le système réel (APFS temporaire) sert aux tests de l'automatique.

**Target Platform**: macOS 14 ou plus.

**Project Type**: application macOS native, trois bibliothèques et une application (inchangé).

**Performance Goals**: **aucun seuil promis.** À **mesurer** (T009) : surcoût de la prise d'observations (50 000 photos), et rapprochement de 1 000 départs parmi 50 000 photos. Consigné avec ses conditions, **jamais** présenté comme performance de l'application entière.

**Constraints**: aucune écriture hors du catalogue ; aucune lecture de contenu ; travail hors du thread d'interface (la découverte l'est déjà) ; annulable ; une seule transaction pour le rapprochement ; nombre de photos suivies **borné par celles qui portent des données**.

**Scale/Scope**: bibliothèques de dizaines de milliers de photos, **centaines à milliers** de photos décidées.

## Constitution Check

| Principe | Verdict |
|---|---|
| I. Trier et retrouver avant l'analyse | Passe. Retrouver ses décisions après un rangement ; aucune IA, aucune analyse d'image. |
| II. Application native et autonome | Passe. Aucune dépendance ; l'index MediaHub n'est pas lu. |
| III. Originaux intacts et collections virtuelles | Passe. **Rien n'est écrit, renommé, déplacé ni supprimé** dans les dossiers (I6, R11) ; un rapprochement ne touche que le catalogue. |
| IV. Catalogue propre et données non confondues | Passe, avec **un point à surveiller** : un rapprochement met à jour des **copies de contexte** (`rel_path`, `lib_id`) de `cull_decision` et `cull_member`. Ce ne sont pas des décisions ; I2 interdit de toucher au reste ; le **conflit** (L2) n'écrase rien sans choix. Les observations (`src_`) et les choix (`cull_`) restent dans des tables séparées. |
| V. Lectures externes et interface réactive | Passe. Le travail est dans la découverte, hors du thread d'interface, annulable ; **aucun hachage** dans la 008. Le hachage futur devra montrer sa progression et être annulable (slice suivante A). |
| VI. Essais proportionnés sur données temporaires | Passe. Fixtures synthétiques ; chaque test vise un risque listé ; la **mesure** (T009) et la **validation manuelle** restent distinguées des tests. |

**Écart avec `docs/` à signaler** : `docs/02-architecture.md`, section 6, décrit `src_fingerprint`, `content_hash`, `image_hash` et une file « À rapprocher » complète. La 008 en livre **un sous-ensemble** et **ne suppose pas** que la distinction photo / fichier / image soit déjà une solution. **À consigner à la clôture seulement** (comme la 007), pas avant validation.

**Complexité réelle à surveiller** :

- **Écrire dans `src_asset` pour déplacer une identité** : mettre à jour la ligne de la photo partie après avoir supprimé la ligne candidate (UNIQUE `(root_id, rel_path)`) ; insérer avec un **identifiant explicite** quand la ligne a déjà été supprimée (invariant I7).
- **Ne jamais attribuer à une autre image** : le piège est la **fausse unicité** (deux fichiers de mêmes taille et date, une copie, un lien dur) et le **faux candidat** (une photo sans donnée qui ressemble). Les règles R1, R2, R4 et la table de `contracts/rapprochement-regles.md` y répondent ; les tests construisent les cas adverses.
- **Les tests existants** qui **fixent** l'ancien comportement (section 10 de `research.md`) : liste fermée, évolution documentée.
- **Les volumes réels sont variés** (HFS+, exFAT, réseau, restaurés) : **un seul système de fichiers a été observé** ; l'automatique est **limité à une liste fermée** et le reste est **proposé ou non résolu**.
- **Les anciennes données** ne reçoivent **aucune identité imposée**.

## Project Structure

### Documentation (cette slice)

```text
specs/008-photo-relocation/
├── spec.md
├── plan.md                              # ce fichier
├── research.md                          # état du code, signaux, cas, stratégie, défauts
├── data-model.md                        # trois tables, valeurs, algorithme, invariants
├── quickstart.md                        # démonstration et cinq contrôles
├── analysis.md                          # cohérence des documents
├── tasks.md
├── contracts/
│   ├── rapprochement-regles.md          # R0 à R11, table de décision, relevé, textes
│   └── rapprochements-interface.md      # avis, ligne, feuille, textes, accessibilité
└── checklists/requirements.md
```

### Source Code (livraisons 1 et 2 écrites)

```text
Sources/CullingCore/
├── Relocation.swift                     # NOUVEAU, pur : FSKind, Observation, Departure, Candidate, Evidence, Verdict, RelocationRules
├── CatalogRelocation.swift              # NOUVEAU : migration v7, observations, reconcile, défaire (L2 : restitue ce qu'une confirmation a réuni, refus `dataChangedSince`), veto, observation
├── RelocationProposals.swift            # NOUVEAU (L2), pur : raisons, `RelocationProposalRules.propose`, `RelocationDecisionChoice`, `RelocationCarry`
├── CatalogRelocationProposals.swift     # NOUVEAU (L2) : propositions à la demande, aperçu, `confirmRelocation`, refus, recherche ; aucune migration
└── Catalog.swift                        # MODIFIÉ : enregistre v7 ; upsertPhotos reçoit des observations (paramètre par défaut)
Sources/CullingMedia/
├── FileObserver.swift                   # NOUVEAU : FileObserving, SystemFileObserver (stat, statfs, volume)
└── Discovery.swift                      # MODIFIÉ : observations par lot ; gardes ; reconcile à la place de removePhotos
Sources/MediaHubCulling/
├── MediaHubCullingApp.swift             # MODIFIÉ : état des rapprochements, avis, actions (défaire, utiliser ce volume, confirmer…)
├── RelocationSheet.swift                # NOUVEAU : RelocationText (pur) et la feuille
├── RelocationProposalViews.swift        # NOUVEAU (L2) : textes de proposition, section « À rapprocher », confirmation, recherche, avis
└── LibraryWindow.swift                  # MODIFIÉ : ligne « Rapprochements » sous la bibliothèque affichée
Scripts/demo-library.sh                  # MODIFIÉ : --relocation, --relocation-move (même garde-fous que les autres)
Tests/
├── Support/RelocationFixtures.swift     # NOUVEAU : scénarios, opérations de fichiers, FakeFileObserver
├── CullingCoreTests/{RelocationRulesTests, RelocationCatalogTests, RelocationMeasureTests, RelocationProposalRulesTests (L2)}.swift
├── CullingMediaTests/{RelocationDiscoveryTests, RelocationProposalDiscoveryTests (L2), RelocationFixtureExportTests}.swift
└── MediaHubCullingTests/{RelocationModelTests, RelocationProposalModelTests (L2)}.swift
(les noms prévus à l'origine — `FileIdentityProbeTests`, `RelocationGuardTests`, `RelocationUndoModelTests`, `RelocationLayoutTests`, etc. — ont été regroupés dans ces fichiers ; voir `tasks.md`)
```

**Structure Decision** : mêmes cibles qu'avant ; **pas de nouvelle cible**. Les règles sont **pures** (`CullingCore`), la prise d'observations est dans `CullingMedia` (accès au système de fichiers, avec une interface substituable), l'interface est dans `MediaHubCulling`.

## Conception

### Règles (`CullingCore/Relocation.swift`, pur)

`RelocationRules.match(departures:candidates:vetoes:)` suit **exactement** la table de `contracts/rapprochement-regles.md`. Sans accès disque ni base ; déterministe, indépendant de l'ordre. `Observation.usableFileNo` applique R1 (liste fermée : **APFS seul** [corrigé], un seul lien, même `st_dev` que la racine, volume connu). Les textes d'explication sont **purs** aussi (`RelocationText`, dans `MediaHubCulling` car ce sont des textes de produit ; les signaux, eux, viennent de `CullingCore`).

### Observations (`CullingMedia/FileObserver.swift`)

`FileObserving` : `observe(url:, root:) -> Observation` (taille, date en nanosecondes, `st_ino`, `st_nlink`, `st_dev`) et `rootIdentity(url:) -> (volumeUUID: String?, fsKind: FSKind, device: dev_t)`. `SystemFileObserver` en est l'implémentation (`stat`, `statfs`, `volumeUUIDStringKey`). **Un seul appel système de plus par fichier**, déjà dans le parcours. `FakeFileObserver` (tests) simule : aucun identifiant (exFAT), identifiant forcé, volume différent, lien dur, erreur.

### Écriture des observations (`Discovery.swift`, sans changement de comportement)

`upsertPhotos(_:inLibrary:observations:)` écrit les observations **dans la même transaction que le lot**. Paramètre par défaut vide : **tous les appelants existants et leurs tests sont inchangés**. Une ligne n'est réécrite que si un champ a changé. **Première étape livrée seule** (T008) : aucun rapprochement, aucun changement de comportement ; les tests existants le prouvent.

### Rapprochement (`CatalogRelocation.swift`)

`reconcileAfterCompleteDiscovery(library:seen:observations:at:)` fait, **en une transaction**, ce que décrit `data-model.md`, « Algorithme ». Il **remplace** l'appel direct à `removePhotos` dans la découverte quand la découverte est complète (`removePhotos` reste, pour les tests existants et comme étape 2 de l'algorithme). Il retourne un **résumé** (nombres retrouvés, restant en attente, supprimés) que la découverte renvoie dans `DiscoveryOutcome.completed`. **Changement de signature minimal** : un champ de plus avec une valeur par défaut, pour ne pas casser les comparaisons de tests existantes (`XCTAssertEqual(outcome, .completed(found:removed:))` ; **vérifié à T002** : si une comparaison existante échoue, on ajoute une variante et on **ne modifie pas** l'assertion).

### Défaire (`CatalogRelocation.swift`)

`undoRelocation(id:)` : transaction décrite dans `data-model.md`. Refuse proprement si la photo a bougé depuis.

### Gardes (`Discovery.swift`)

- **Volume** : au début de la découverte, `SystemFileObserver.rootIdentity` ; comparaison avec `src_root.volume_uuid` ; **différent et connu des deux côtés** → découverte **non destructive** (aucun départ, aucune suppression, aucun rapprochement) ; avis ; `Catalog.useVolume(libraryID:)` met l'identité à jour.
- **Dossier suspect** : après le parcours complet, si `seen.isEmpty` et le catalogue connaît des photos, ou `seen.count < 0,5 × connues` pour au moins 20 connues → **aucun départ, aucune suppression** ; avis ; `Catalog.forceRemoval(libraryID:)` pour « Retirer quand même ».

### Interface (`MediaHubCulling`)

`AppModel` publie le **résumé** et les listes (Retrouvées, À rapprocher) par une **observation du catalogue** (comme les collections), l'avis, et les actions ; **pas de nouvelle vue** (`ViewScope` inchangé). `RelocationSheet.swift` : feuille et textes. `LibraryWindow.swift` : une ligne conditionnelle sous la ligne de la bibliothèque affichée.

### Données de démonstration

`Scripts/demo-library.sh --relocation [dossier]` crée un dossier de **20 photos synthétiques** (marqueur `.culling-demo-fixtures`) ; `--relocation-move [dossier] rangement|copie|remplacement` applique **une seule fois par étape** (marqueur) des opérations **nommées** (`rangement` : renommer, déplacer, échanger deux noms ; `copie` : copier avec dates conservées puis supprimer l'original ; `remplacement` : une autre image au même chemin) par un test d'export (comme `--vanish`, qui renomme et supprime déjà des fichiers nommés d'un dossier de démonstration **qu'il a créé**). Refus d'un dossier sans marqueur, d'un lien symbolique, hors des répertoires temporaires. **Jamais** sur une bibliothèque réelle.

## Risques

| Risque | Parade |
|---|---|
| **Attribution à tort** (le cœur du sujet) | R1, R2, R4, tests adverses, mutations M01 à M06, M11 |
| **Perte de données utilisateur** à l'écriture des identités | une transaction (R7) ; I2 ; échec simulé ; défaire |
| **Les tests existants** fixent l'ancien comportement | liste fermée (`research.md`, section 10) ; caractérisation T003 **avant** ; observateur sans identifiant pour garder l'ancien comportement dans une variante |
| **Volumes variés**, un seul observé | automatique limité à APFS ([corrigé] HFS+ retiré) ; le reste non résolu en L1 (proposé en L2) ; « non vérifié » dans tous les documents |
| **Faux rapprochement après réécriture atomique ou service de synchronisation** | un identifiant différent n'est jamais une preuve d'une autre image ; un départ non résolu ne perd rien |
| **Dossier vidé à tort suppose une suppression en masse** | garde de volume, garde de dossier suspect ; départs non destructifs |
| **Coût** des observations et du rapprochement | `stat` déjà dans le parcours ; écritures seulement si changement ; recherches indexées ; **mesure T009**, non promise |
| **Identifiant explicite** réutilisé | I7, test adverse (id existant, id jamais vu) |
| **Notifications d'interface** (`ValueObservation`) pendant la transaction | une seule émission ; test de non-régression des observations (`DecisionGridTests` etc. inchangés) |
| **Le futur hachage** | hors 008 ; `src_file_obs` extensible sans toucher aux autres tables |

## Matrice de tests (tout est temporaire)

| Famille | Fichier | Ce qui est éprouvé |
|---|---|---|
| Règles | `RelocationRulesTests` | table du contrat (toutes les lignes), listes aléatoires à graine fixe : ordre, usage unique, jamais d'automatique sans preuve forte, échange de noms, lien dur |
| Catalogue | `RelocationCatalogTests` | `v1`–`v6` identiques, contraintes, I1 à I9, transaction (échec simulé), défaire, veto, **retour arrière** |
| Essai système | `FileIdentityProbeTests` | table de `research.md`, section 3, rejouable (**constats d'un système**) |
| Caractérisation | `RelocationBaselineTests` | annulation, `hadErrors`, `missing`, orphelins, oubli des membres : **comportement actuel**, avant tout code |
| Observations | `RelocationObservationTests` | prises par lot, non réécrites sans changement, `baseline` / `observed`, lien dur, sous-montage simulé, rien écrit dans le dossier |
| Découverte réelle | `RelocationDiscoveryTests` | US1 en entier + non-cas (remplacement, supprimer puis recréer, copie, copie puis suppression, lien dur, réécriture atomique, métadonnées modifiées avec renommage) |
| Gardes | `RelocationGuardTests` | dossier absent, inaccessible, sous-dossier illisible, annulation, volume différent, vide ou presque, échec dans la transaction : **catalogue identique** (I8) |
| Modèle | `RelocationModelTests`, `RelocationUndoModelTests`, `RelocationProposalModelTests` | avis, listes, explication, défaire, sélection et clavier, périodes/filtres/collections/personnes cohérents, propositions, veto, conflit |
| Disposition | `RelocationLayoutTests` | feuille à la largeur minimale, 60 lignes, chemins longs, ligne de la barre sans effet sur l'arbre des périodes |
| Démonstration | `RelocationDemoFixturesTests` | le script ne contient aucun `rm`, refuse sans marqueur, applique une fois |
| Mesure | `RelocationMeasureTests` | durées **affichées**, jamais assertées ; seule la justesse l'est |
| Compatibilité | tous les tests existants | [corrigé] 6 attentes de schéma changées ; 3 suites de comportement lancées avec un observateur sans identifiant (assertions inchangées) ; reste inchangé |

**Mutations** (T032) : seize modifications ciblées (`contracts/rapprochement-regles.md`, section 6), sur une **copie** du dépôt, restauration contrôlée par SHA-256.

## Ordre de réalisation

1. **Préparation** : fixtures et observateur de test ; essai de système rejouable ; **caractérisation de l'existant** (aucun code de production).
2. **Fondations** : règles pures + tests ; migration `v7` + tests ; prise d'observations **sans changement de comportement** ; mesure. **Checkpoint** : [corrigé] tests existants verts, hors les 9 fichiers listés dans `verification.md`.
3. **US1** (automatique). 4. **US2** (expliquer, défaire, feuille). 5. **US3** (gardes).
6. **POINT D'ARRÊT 1 : livraison 1** présentée à l'utilisateur (démonstration, trois contrôles) ; **attendre sa validation**.
7. **US4** (propositions, confirmation, conflits) : seulement après.
8. **Finition** : démonstration, mutations, documents, vérification, **POINT D'ARRÊT 2**.

## Complexity Tracking

| Écart | Pourquoi | Alternative plus simple rejetée |
|---|---|---|
| **Écrire dans `src_asset`** pour déplacer une identité | la ligne **est** l'identité ; tout y est rattaché | ré-attacher les données à la nouvelle ligne : conflits plus nombreux, journal plus lourd (`research.md`, D3) |
| **Trois tables** | observations (recalculables) ≠ choix de l'utilisateur ≠ refus | une seule table : mélange `src_` et `cull_`, contraire à la constitution IV |
| **Un observateur de fichiers substituable** | tester un volume sans identifiant fiable sans disque exFAT | tests seulement sur APFS : l'ambigu et le non fiable resteraient non éprouvés |
| **Liste fermée de tests à faire évoluer** | le comportement change **volontairement** | ne pas y toucher : impossible, ils fixent l'ancien comportement |
