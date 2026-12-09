# Implementation Plan : Recherche par contenu dans l’interface

**Branch** : `042-recherche-par-contenu` (répertoire de la spécification ; aucune branche git créée) | **Date** : 2026-12-09 | **Spec** : [spec.md](spec.md)

**Input** : Feature specification from `/specs/042-recherche-par-contenu/spec.md`

**Statut** : spécifiée, planifiée, tâches écrites le 2026-12-09. **Aucun code.** Pas de commit tant que la slice n’est pas validée ; pas de push sans demande. Aucune modification de `Scripts/`.

## Summary

La 041 a livré l’index sémantique (vecteurs d’images persistants, états, péremption), mais rien ne permet à un utilisateur de s’en servir : pas de tour de texte, pas de tokenizer, pas d’import de modèle, pas de bouton d’analyse, pas de champ. Cette slice ajoute le parcours complet : **importer un modèle, lancer l’analyse, décrire une photo, voir la grille classée par proximité**, dans la vue courante et avec les filtres existants.

Choix structurants (détail et alternatives dans [research.md](research.md)) :

- le classement porte sur les **entrées présentées** (039) **après** vue et filtres ; un couple est classé par son JPEG ;
- un balayage **exact** sur une matrice FP16 résidente (≤ 130 000 vecteurs), converti par blocs ;
- la tour de texte a **son propre manifeste** couplé à l’espace d’image : l’espace et l’index existants ne changent pas, **rien n’est réindexé** ;
- le tokenizer est écrit dans l’application, derrière une **porte** (T008) avec un repli borné (T009) ;
- le résultat est **figé** ; « Actualiser » est explicite ; aucun score n’est affiché ;
- le modèle de texte est chargé à la première requête et **déchargé après 300 s**.

## Technical Context

**Language/Version** : Swift 5.9, SwiftPM, macOS 14+, Apple Silicon.

**Primary Dependencies** : GRDB (existant). Core ML (cpuOnly), Accelerate, ImageIO : composants du système. **Aucune nouvelle dépendance SPM**, sauf le repli T009 (`swift-transformers` 1.4.0 épinglé, `CullingMedia` seulement) si la porte T008 échoue.

**Storage** :

- Aucune table, aucune migration ([data-model.md](data-model.md)).
- Un paquet de modèle sous `Application Support/<app>/SemanticModel/<packageID>/` (copie vérifiée, non versionnée).
- Lecture seule de `ai_embedding` et de `src_asset`.

**Testing** : XCTest ; encodeur de texte, découpage de référence et corpus **synthétiques** ; aucun poids ; fixtures texte seules (`fixtures/tokenizer-golden.json`) ; un test opt-in avec le paquet réel (`MEDIAHUB_SEMANTIC_MODEL_ROOT`). Mutations ciblées sur copie jetable (constitution VI). Pas de test qui dépende de la durée d’exécution : horloge injectée.

**Target Platform** : macOS 14+, sandbox sans `network.client`.

**Performance Goals** : valeurs proposées, **non assertées** ([spec.md](spec.md) NFR-001 à 006, [measures.md](measures.md) à créer en T036).

**Constraints** : aucune écriture photo, `catalog.sqlite` ou `ai_` ; interface réactive ; aucun nouveau droit ; `FilterCriteria` inchangé ; `librarySortDirection` inchangé. Extension HEIC/HEIF (T048+) : **aucune** dépendance SPM nouvelle, **aucun** changement du manifeste image 041 ni de l’identité d’espace ; prétraitement inchangé (orientation EXIF toujours ignorée en production).

**Scale/Scope** : ≈ 10 fichiers sources, ≈ 20 fichiers de tests, 40 tâches. Bibliothèque visée : quelques dizaines de milliers de photos ; plafond 130 000.

## Constitution Check

*GATE : à franchir avant la Phase 0 ; contrôle renouvelé après la Phase 1.*

| Principe | Verdict |
|---|---|
| I. Trier avant IA | **Conforme** : la recherche aide à retrouver et à trier ; elle ne décide rien, n’écrit aucune décision, n’ajoute ni note ni mot-clé. Usage visible dès la slice (champ, grille). |
| II. Application native | **Conforme** : Swift, Core ML, Accelerate ; aucun runtime Python en production (le script de paquet T035 est un **outil de préparation**, hors application). |
| III. Originaux intacts | **Conforme** : lecture seule ; FR-017 testé par empreintes. |
| IV. Données non confondues | **Conforme** : le paquet de modèle est un état d’application ; les vecteurs restent en `ai_` ; la requête n’est jamais stockée avec les photos. |
| V. Interface réactive, sans réseau | **Conforme** : encodage, lecture et balayage hors du fil principal, génération contre les résultats périmés, import local, aucun droit réseau. |
| VI. Essais proportionnés | **Conforme** : données synthétiques, vrai modèle opt-in, mutations ciblées M1–M5 sur copie jetable, pas de photothèque personnelle. |

Re-contrôle après [research.md](research.md), [data-model.md](data-model.md), [contracts/](contracts/) : **conforme**, sans amendement. Deux points à surveiller (non bloquants) : (1) la constitution ne nomme toujours pas Core ML ni Accelerate comme composants autorisés — situation déjà portée par la 041 ; (2) le texte de l’« Actualiser » ne doit pas devenir un rafraîchissement automatique en cours de route (le résultat figé est une exigence, FR-008).

## Project Structure

### Documentation (this feature)

```text
specs/042-recherche-par-contenu/
├── spec.md
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── tasks.md
├── measures.md          # créé en T036
├── verification.md      # créé en T040
├── checklists/
│   ├── requirements.md
│   └── recherche.md     # checklist manuelle
├── contracts/
│   ├── modele-texte.md
│   ├── tokenizer.md
│   ├── classement.md
│   ├── interface.md
│   └── validation.md
├── fixtures/
│   ├── README.md                # T004
│   └── tokenizer-golden.json    # T004
└── outils/
    └── ajouter-manifeste-texte.py   # T035
```

### Source Code (planned — not created in this command)

```text
Sources/CullingCore/
├── SemanticSearchTypes.swift       # SearchCut, CoverageReport, ContentQuery, états
└── SemanticSearchCorpus.swift      # lecture en bloc, matrice FP16, jeton d’invalidation

Sources/CullingMedia/
├── MSigLIPTokenizer.swift          # chaîne complète, porte T008
├── SemanticTextBundle.swift        # manifeste de texte, couplage, empreintes
├── SemanticTextEncoding.swift      # protocole + mock + contrôle de fidélité
├── CoreMLSemanticTextEncoder.swift # cpuOnly, déchargement 300 s
├── SemanticModelStore.swift        # import atomique, retrait
├── ExactScan.swift                 # blocs, vImage, sgemv, tas borné
└── ContentRanking.swift            # entrées, éligibilité, coupe, couples

Sources/MediaHubCulling/
├── ContentSearchController.swift   # génération, annulation, cache de requête
├── ContentSearchText.swift         # textes uniques
├── MediaHubCullingApp.swift        # (modifié) état recherche par contenu, branchement dans recomputeDisplayedPhotos
├── FilterBar.swift                 # (modifié) mode + pastille + en-tête
└── (panneau d’état, import, ligne de Réglages)

Tests/
├── MSigLIPTokenizerEngineTests.swift, MSigLIPTokenizerGoldenTests.swift
├── SemanticTextBundleTests.swift, SemanticTextEncodingTests.swift, SemanticTextSelfCheckTests.swift
├── SemanticTextEncoderLifecycleTests.swift, SemanticModelStoreTests.swift
├── SemanticSearchTypesTests.swift, SemanticSearchCorpusTests.swift, ExactScanTests.swift
├── ContentRankingTests.swift, ContentRankingCoupleTests.swift, ContentRankingStalenessTests.swift
├── ContentSearchCharacterizationTests.swift, ContentSearchControllerTests.swift
├── ContentSearchModelTests.swift, ContentSearchModeTests.swift, ContentSearchTextTests.swift
├── ContentSearchGridTests.swift, ContentSearchLayoutTests.swift
├── ContentSearchModelAvailabilityTests.swift, ContentSearchAnalysisTests.swift, ContentSearchRefreshTests.swift
├── ContentSearchNoNetworkSourceTests.swift, ContentSearchNoWriteTests.swift
└── ContentSearchRealModelOptInTests.swift   # opt-in
```

**Structure Decision** : le **calcul** (corpus, balayage, classement, tokenizer, encodeur, import) vit dans `CullingCore`/`CullingMedia`, testable sans interface, comme l’indexation de la 041. Le **contrôleur**, les textes et le branchement sont dans `MediaHubCulling`. `FilterCriteria` n’est pas touché : la pastille « Contenu » est un état du contrôleur, pas un critère de filtre.

## Phases (implémentation — future)

| Phase | Contenu | Tâches | Preuve |
|---|---|---|---|
| 0 | Types, NOTICE, références du tokenizer | T002–T004 | invariants, fichier versionné |
| 1 | Tokenizer + **porte** | T005–T008 (T009) | égalité exacte des identifiants |
| 2 | Tour de texte, import, corpus, balayage, classement | T010–T017 | V-03 à V-15 |
| 3 | US1 : contrôleur, mode, pastille, tri, en-tête, grille | T018–T025 | V-16 à V-21, V-27 |
| 4 | US2 : disponibilité, panneau d’import, Réglages | T026–T028 | V-08 et mise en page |
| 5 | US3 : analyse depuis l’interface, « Actualiser » | T029–T030 | V-24, V-25 |
| 6 | US4–US5 : détails, couples, collection intelligente, aucune écriture, mutations | T031–T032 | V-14, V-22, V-23, M1–M5 |
| 7 | US6 : modèle réel, essai manuel, outil de paquet, mesures | T033–T036 | V-18, mesures, checklist |
| 8 | Clôture | T037–T040 | build, tests, `verification.md` |

**Premier incrément livrable** : fin de la Phase 2 (cœur testable sans interface), puis Phase 3 avec doubles. **Pas de clôture** avant les Phases 4 et 5 : sans import ni analyse, l’utilisateur ne peut rien faire.

## Risk Register

| Risque | Mitigation |
|---|---|
| Écart du tokenizer maison avec la référence (Unicode, charsmap) | Porte T008 : égalité **exacte** ; repli T009 borné ; décision consignée |
| Modèle de texte lourd (~750 Mo, pic ~1 Go) sur 8 Gio | Chargement à la demande, déchargement après 300 s, `cpuOnly` ; **mesure à faire**, Mac 8 Gio déclaré non mesuré |
| Résultat périmé affiché après un changement rapide | Génération monotone (V-16), mutation M4 |
| Classement avant filtre, ou photo filtrée ramenée | Ordre fixe vue → filtres → entrées → classement ; mutation M1 |
| Vecteur périmé servi par la lecture en bloc | Test d’équivalence avec `servedEmbeddingRecord` (V-09) ; mutation M2 |
| Score copié sur un DNG de couple | V-14 ; mutation M3 |
| Modification involontaire de la grille sans recherche | Caractérisation T018 **avant** T020, verte inchangée après |
| Paquet du POC incomplet pour l’import | Outil T035 ; refus avec raison en mots simples ; essai sur le vrai paquet en T033–T034 |
| Qualité réelle en français non démontrée par les tests | Déclarée dans `verification.md` ; checklist manuelle ; aucune promesse de précision dans l’interface |
| `docs/` déjà modifiés par l’utilisateur | T038 limité à des lignes ciblées, relues |

## Complexity Tracking

| Écart potentiel | Pourquoi | Alternative rejetée |
|---|---|---|
| Tokenizer via `swift-transformers` 1.4.0 (T009) | Porte T008 verte (219 + 8 562 + 7 200 cas, 0 écart) ; décodage hors ligne du `tokenizer.json` importé ; dépendance limitée à `CullingMedia` | Réécriture complète Unigram + charsmap 250k pièces (risque et coût élevés) ; **moteur Unigram synthétique local** conservé pour `MSigLIPTokenizerEngineTests` seulement |
| Manifeste de texte distinct | Garde l’empreinte du manifeste d’image = empreinte de l’espace ; évite toute réindexation | Modifier le manifeste d’image (invalide l’index existant) |
| Matrice FP16 résidente + conversion par blocs | Pas de copie FP32 complète (≈ 400 Mio à 130 000) | Matrice FP32 (trop lourde sur 8 Gio) ; lecture SQLite à chaque requête (trop lente) |
| Résultat figé + « Actualiser » | Une grille qui bouge sous la souris est inutilisable pour trier | Rafraîchissement continu |
| Aucun plancher de score | Pas de seuil défendable avant les mesures de la slice 4 | Seuil fixe arbitraire |
