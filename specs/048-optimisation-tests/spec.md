# Feature Specification : optimisation de la suite de tests

**Feature Branch** : `048-optimisation-tests` (proposée, indépendante du nom de branche git)

**Created** : 2026-12-11

**Status** : **Phase 2 profils (2026-12-11)** — `core` (~16 s), `fast` (~70 s), `integration` (~283 s), `full` (~367 s) ; L5 pilote hôte partagé à reprendre. Détail : [measures.md](measures.md), [verification.md](verification.md).

**Input** : Réduire le coût mural de `swift test` (compilation debug incluse lors des relances) sans retirer ni affaiblir un test ; boucle rapide pour le travail quotidien ; `swift test` par défaut inchangé en sémantique (même tests exécutés en profil « complet »).

**Références** : [Tests/README.md](../../Tests/README.md), [measures.md](measures.md), [research.md](research.md), [07-slices-possibles.md](../../docs/05-recherche-semantique/07-slices-possibles.md) (049 = qualité des requêtes).

## Problème

Aujourd’hui une passe complète coûte **~9 min** d’exécution seule sur journaux récents (046 : **533,7 s** pour trois bundles en série, hors compilation incrémentale **~8,5 s**), et **~14,5 s** de build debug sur une passe plus froide (044). Avec recompilation après changements, relances après échec et attente sérielle des bundles, l’expérience ressentie atteint **15–30 minutes**. Les causes mesurées sont documentées dans [research.md](research.md) (fenêtres recréées, `Task.sleep` réels, tests de mesure et scripts toujours actifs, pas de parallélisme inter-bundles).

## Objectifs chiffrés (à valider après implémentation — baseline dans [measures.md](measures.md))

| Métrique | Cible | Périmètre |
|----------|--------|-----------|
| **Suite complète** | ≤ **5–6 min** mural | Hors première compilation « à froid » sur machine de référence ; profil `full` = comportement actuel de `swift test` (même ensembles de tests, mêmes assertions) |
| **Boucle rapide** | ≤ **60–90 s** | Profil `fast` : logique, présentation pure, média sans fenêtre, sans scripts de build ni mesures lourdes |
| **Garanties** | **0** test supprimé ; **0** assertion affaiblie ; tout test désactivé ou déplacé **documenté** dans Tests/README et contrat validation |
| **Stabilité** | **3** passes `full` consécutives **vertes** ; si parallélisme activé : **3** passes consécutives en mode parallèle sans flake |

## Décisions de principe (non négociables)

- Aucune réduction de couverture fonctionnelle : les mêmes cas restent exécutables via le profil **complet**.
- **`Sources/`** de l’application : modification **uniquement** pour injection d’horloge (ou équivalent testable) **strictement nécessaire** et justifiée dans le plan ; pas de refonte de modules pour le build sans preuve de gain dans les mesures.
- Tests par défaut : **pas** de bibliothèque ni modèle réels (inchangé) ; variables `MEDIAHUB_*` et opt-in existants restent opt-in.
- `swift test` sans script : continue d’exécuter le profil **complet** (équivalent `./Scripts/test.sh full` une fois le script livré).
- Ne pas modifier les specs des autres slices.

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Boucle rapide après un changement local (Priority: P1)

En travaillant sur le catalogue ou la média, le développeur lance un profil **rapide** et obtient un signal de non-régression en moins de deux minutes.

**Independent Test** : `./Scripts/test.sh fast` sur machine de référence, build incrémentale déjà faite, temps mural ≤ 90 s (mesuré dans measures APRÈS).

**Acceptance Scenarios** :

1. **Given** build tests à jour, **When** `fast`, **Then** tous les tests du profil fast passent et le décompte exécuté est publié en fin de script.
2. **Given** un test UI exclus du profil fast, **When** `full`, **Then** ce test est toujours exécuté.

---

### User Story 2 — Confiance avant merge / clôture slice (Priority: P1)

Avant une clôture ou un push important, le développeur lance le profil **complet** en un seul geste, avec environnement nettoyé, et obtient le même nombre de tests qu’aujourd’hui.

**Independent Test** : comparer décompte exécuté + ignorés entre AVANT et APRÈS sur journal archivé ; [contracts/validation.md](contracts/validation.md).

**Acceptance Scenarios** :

1. **Given** journal AVANT slice046, **When** `full` APRÈS, **Then** nombre de tests exécutés identique (±0) et ignorés documentés identiques sauf déplacements opt-in explicités.
2. **Given** trois passes `full` consécutives, **When** parallélisme activé, **Then** 0 échec intermittent sur les suites sérielles fenêtre/focus.

---

### User Story 3 — Travail UI inspecteur / filtres / recherche (Priority: P2)

Après modification de disposition ou d’interaction fenêtre, le développeur lance le profil **interface** sans attendre toute la suite média lourde.

**Independent Test** : `./Scripts/test.sh ui` ≤ 4 min (objectif intermédiaire, mesuré APRÈS).

---

### User Story 4 — Mesures et scripts isolés (Priority: P2)

Les tests de **mesure** (durées affichées, non assertées) et les tests qui **compilent Release** ou lancent des **scripts d’installation** ne ralentissent plus la boucle par défaut.

**Acceptance Scenarios** :

1. **Given** `fast` ou `full` sans variable opt-in, **When** exécution, **Then** `TechnicalScaleProbeTests`, `RelocationMeasureTests`, `InstallAppScriptTests` (et liste contractuelle) ne s’exécutent pas **ou** sont déjà couverts par opt-in documenté.
2. **Given** variable documentée, **When** opt-in, **Then** comportement de mesure inchangé.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-048-01** : Produire et maintenir [measures.md](measures.md) avec profil **AVANT** (fait sur journaux 044/046) puis **APRÈS** chaque levier majeur.
- **FR-048-02** : Livrer `./Scripts/test.sh` avec sous-commandes `fast`, `ui`, `full` ; nettoyage des variables d’environnement `MEDIAHUB_*`, `CULLING_*` non désirées au démarrage ; affichage du décompte et du temps mural.
- **FR-048-03** : Profil **fast** : inclure `CullingCoreTests`, tests purs `CullingMediaTests` et `MediaHubCullingTests` sans hôte fenêtre (règles dans [research.md](research.md) § profils) ; exclure mesures, scripts, opt-in déjà existants.
- **FR-048-04** : Profil **ui** : ajouter suites **série** fenêtre/clavier/disposition/interaction listées dans [contracts/validation.md](contracts/validation.md) ; pas de parallélisme intra-groupe UI.
- **FR-048-05** : Profil **full** : équivalent à `swift test` actuel (trois bundles, même filtres d’exclusion implicites XCTest) ; après optimisation, accepter parallélisme **inter-bundles** et/ou `swift test --parallel` pour les tests hors groupe série si gain mesuré et stable.
- **FR-048-06** : Remplacer les **attentes réelles** basées sur `Task.sleep` pour assertions négatives (sémantique auto-start, pause, indexation) par **horloge injectable** ou simulation de temps sans dormir le processus (preuve : tests passent en &lt; 0,5 s chacun là où ils prenaient ~2 s).
- **FR-048-07** : **Partage par classe** : hôtes fenêtre, catalogues temporaires et fixtures disque communs `setUp` / `tearDown` de classe lorsque l’isolation par test n’est pas requise (documenter exceptions dans research).
- **FR-048-08** : Tests de **mesure** et **sondes** : opt-in par variable ou tag de plan de test, seuils documentés dans Tests/README ; défaut = non exécutés dans fast.
- **FR-048-09** : Mettre à jour [Tests/README.md](../../Tests/README.md) : commandes, profils, temps mesurés AVANT/APRÈS, liste des opt-in.
- **FR-048-10** : [contracts/validation.md](contracts/validation.md) — critères d’acceptation merge.

### Key Entities

- **Profil d’exécution** : `fast` | `ui` | `full` — ensemble de filtres et ordre d’exécution.
- **Groupe série UI** : suites dépendant de fenêtre clé, focus, feuilles, ou instables en parallèle.
- **Journal de profil** : fichier horodaté (ex. `.build/test-profile-048.log`) produit par le script.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-048-01** : Temps mural `full` ≤ 360 s (build incrémentale typique déjà effectuée) sur machine de référence, **3** mesures consécutives.
- **SC-048-02** : Temps mural `fast` ≤ 90 s, **3** mesures consécutives.
- **SC-048-03** : Décompte tests exécutés/ignorés identique au baseline 046 pour `full`.
- **SC-048-04** : Aucun test &gt; 5 s en profil `fast` (hors opt-in explicite).
- **SC-048-05** : Documentation Tests/README à jour avec tableau AVANT/APRÈS.

## Assumptions

- Machine de référence : même classe que les journaux 044/046 (arm64, macOS 26.7.3, **18** cœurs logiques, SwiftPM debug).
- Les journaux `.build/slice044-full-swift-test.log` et `slice046-full-swift-test.log` reflètent une exécution **série** des trois bundles XCTest.
- Pas de changement CI distant requis dans cette slice sauf documentation ; intégration CI = décision ultérieure.
- Le répertoire `.cursor` ne contient pas de `rules/` projet au 2026-12-11 ; seules les skills speckit locales s’appliquent.

## Clarifications — questions bloquantes

| ID | Question | Recommandation si silence |
|----|----------|---------------------------|
| Q-048-1 | Parallélisme par défaut dans `full` : `swift test --parallel` global ou seulement trois `.xctest` en parallèle via script ? | **Script** : build unique puis `xcrun xctest` parallèle sur 3 bundles, avec groupe UI exécuté en série à l’intérieur de `MediaHubCullingTests` ; éviter deux `swift test` simultanés (verrou `.build`). |
| Q-048-2 | `InstallAppScriptTests` / `RunAppScriptTests` : opt-in ou conservés dans `full` ? | **Opt-in** `CULLING_SCRIPT_BUILD_TESTS=1` pour `full` et `ui` ; restent obligatoires avant release via checklist manuelle ou job dédié. |
| Q-048-3 | Horloge injectable : protocole partagé test + prod ou cible `#if DEBUG` uniquement ? | **Protocole interne** avec implémentation production = horloge réelle ; tests utilisent faux avance temps ; pas de `#if DEBUG` dans les branches métier. |

## Out of Scope

- Refonte modulaire SwiftPM uniquement pour accélérer la compilation (sauf preuve &gt; 60 s gagnées sur mesure).
- Réduction du nombre de tests layout (fusion) sans conservation des assertions.
- Optimisation RELEASE ou campagnes perf produit (slice 012 déjà opt-in).
- Qualité des requêtes sémantiques → **slice 049**.