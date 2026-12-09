# Recherche et décisions : Chercher par contenu dans l’interface

**Date** : 2026-12-09. Phase 0 du plan. Chaque décision a sa raison et ses alternatives. Les constats « code » ont été relus dans `Sources/` le 2026-12-09.

## 0. Constats sur le code existant

| # | Constat | Où | Effet |
|---|---|---|---|
| C1 | `startSemanticIndexing` n’est appelée par aucune vue. | `AppModel+SemanticIndexing.swift` ; recherche `rg startSemanticIndexing Sources` | Il faut un déclencheur visible. |
| C2 | L’application de production utilise `SemanticIndexingServices.productionUnconfigured()` : encodeur qui jette `manifestMissing`. | `SemanticIndexingServices.swift`, `MediaHubCullingApp.swift` (init de `AppModel`) | L’import doit produire une configuration réelle. |
| C3 | `SemanticModelBundle.load` exige `msiglip-image-fp16-bundle-manifest.json` dont **le SHA-256 est l’empreinte de l’espace** (`e1550aac…`). | `SemanticModelBundle.swift`, `SemanticVectorSpace.msiglipImageFP16V1` | Le manifeste d’image ne doit pas être modifié : le modifier change l’espace et invalide tout. |
| C4 | `tokenizerRevision = "none-indexation-image-only"` dans l’espace actif. | `SemanticVectorSpace.swift` | L’identité de la tour de texte ne peut pas passer par l’espace d’image. |
| C5 | Aucun fichier de `Sources/` ne contient d’encodeur de texte ni de tokenizer. | `rg -i tokenizer Sources` | À écrire. |
| C6 | Un seul chemin de lecture « servie » : `servedEmbeddingRecord` (une photo à la fois, rouvre le fichier à chaque appel dans `AppModel.servedSemanticEmbedding`). | `SemanticIndex.swift` l. 736, `AppModel+SemanticIndexing.swift` l. 194 | Inutilisable tel quel pour 30 000 entrées ; lecture en bloc à écrire avec la **même** règle. |
| C7 | Le résultat affiché naît dans `recomputeDisplayedPhotos()` : vue → filtres → ordre → `BrowsePublication.entries`. | `MediaHubCullingApp.swift` l. 1855 | Point d’insertion unique du classement. |
| C8 | `FilterChip` et `filterChips` sont un enum et une liste dans `AppModel`. Le champ de nom filtre à chaque frappe. | `MediaHubCullingApp.swift` l. 2580–2720, `FilterBar.swift` `FilterSearchField` | La pastille « Contenu » est une chip de plus, sans entrer dans `FilterCriteria` (qui sert aux collections intelligentes). |
| C9 | « Trier » connaît `LibrarySortDirection` (`ascending`/`descending`), persisté. | `LibraryPresentation.swift`, `FilterBar.swift` | « Proximité » est un état de session, pas une valeur persistée. |
| C10 | `BrowseEntry.identity` d’un couple est l’identité du JPEG ; `memberIDs` = [JPEG, DNG]. | `CapturePair.swift` | Le vecteur d’une entrée est celui de `identity`. |
| C11 | La 041 refusait DNG et HEIC ; la 042 **admet HEIC/HEIF** (même prétraitement que JPEG). | `SemanticImageEncodingFormats.swift` | Un DNG seul n’a jamais de vecteur ; il reste « non pris en charge ». Un HEIC anciennement `encoder-refuses-heic` repasse en `pending` à la prochaine analyse. |
| C12 | `CoreMLSemanticImageEncoder` : `computeUnits = .cpuOnly`, file dédiée, vérification des formes d’entrée et de sortie à l’initialisation. | `CoreMLSemanticImageEncoder.swift` | La tour de texte reprend ce patron (CPU seul, vérification d’E/S). |

## 1. Décisions

### R1 — Fournir le modèle par import d’un dossier, avec copie

- **Décision** : bouton « Importer un modèle… » (`NSOpenPanel`, dossier), vérification, **copie** dans `Application Support/<app>/SemanticModel/`, attente dans un dossier de staging, renommage atomique.
- **Raison** : le contrat de la 041 renvoie l’import « à la recherche, ou juste avant » ; sans lui, la fonction n’existe pas dans l’application de production (C1, C2). Le sandbox interdit le réseau : un import local est la seule voie ([03](../../docs/05-recherche-semantique/03-architectures.md) § 10). Une copie (≈ 750 Mo) évite de dépendre d’un volume externe ou d’un signet qui se périme.
- **Alternatives** : (a) variable d’environnement `MEDIAHUB_SEMANTIC_MODEL_ROOT` seule — inutilisable par une personne ; (b) signet vers le dossier d’origine, sans copie — fragile (volume démonté, dossier déplacé), et les vérifications d’empreinte devraient être refaites à chaque lancement sur un disque externe ; (c) modèle dans le `.app` — décision de distribution non prise, voir la 041. La variable d’environnement reste en **secours de développement** et pour les tests opt-in.

### R2 — Ne pas changer l’espace d’image ; tour de texte à manifeste propre

- **Décision** : le manifeste d’image reste le fichier de la 041, octet pour octet. Un **second manifeste** `msiglip-text-fp16-bundle-manifest.json` décrit la tour de texte : modèle compilé, entrées/sorties, artefacts du tokenizer, et surtout `pairedImageVectorSpaceID`, `modelRevision`, `dimension`, `normalization`. Le chargeur vérifie qu’ils égalent ceux de l’espace actif. Un contrôle de fidélité à l’import encode trois phrases de référence et compare à des vecteurs attendus.
- **Raison** : C3 et C4. Une recherche texte→image n’a de sens que si les deux tours viennent du **même** point de contrôle ; cette égalité se vérifie par la révision du modèle, la dimension, la normalisation **et** le contrôle de fidélité, pas par l’identité du vecteur d’image. Aucune réanalyse.
- **Alternatives** : (a) fusionner dans un manifeste unique v2 → l’empreinte de l’espace change → réanalyse de toute la photothèque, inacceptable pour un défaut de packaging ; (b) créer un espace v2 « image + texte » → idem ; (c) ne rien vérifier du couplage → risque de comparer des vecteurs d’autres modèles, silencieusement faux.
- **Conséquence à écrire dans la vérification** : le champ `tokenizerRevision` de l’espace d’image reste « none-indexation-image-only » ; l’identité du tokenizer est portée par le manifeste de texte. Écart documenté, pas d’amendement.

### R3 — Découpage en jetons écrit dans l’application, avec porte de décision

- **Décision** : implémenter dans `CullingMedia` la chaîne de [chaine-tokenizer-msiglip.md](../../docs/05-recherche-semantique/etape-3/chaine-tokenizer-msiglip.md) : normalisation `Precompiled` (charsmap SentencePiece), retrait de `/`, `<`, `>`, minuscules, espaces, Metaspace `▁`, Unigram par Viterbi, `</s>` final, troncature à 64, remplissage par 1. Les artefacts (`tokenizer.json`, ≈ 16 Mo) sont des fichiers du paquet importé, vérifiés par empreinte. **Porte T008** : égalité exacte des `input_ids` sur les jeux de référence (≈ 300 cas versionnés + 8 562 FR et 7 200 EN du prototype, en opt-in local). Si la porte échoue : T009, `swift-transformers` 1.4.0 épinglé, limité à `CullingMedia`.

#### Journal porte T008 (2026-12-09)

| Jeu | Cas | Écarts | Preuve |
|---|---:|---:|---|
| `fixtures/tokenizer-golden.json` | 219 | 0 | `MSigLIPTokenizerGoldenTests.testGoldenIdsAgainstRealTokenizerWhenModelRootSet` avec `MEDIAHUB_SEMANTIC_MODEL_ROOT` → dossier `etape-1/modeles/msiglip` |
| Corpus FR (opt-in) | 8 562 | 0 | `MSigLIPTokenizerGoldenTests.testOptInCorpusFrWhenModelRootSet` |
| Corpus EN (opt-in) | 7 200 | 0 | `MSigLIPTokenizerGoldenTests.testOptInCorpusEnWhenModelRootSet` |
| Moteur Unigram synthétique | 8 scénarios | 0 | `MSigLIPTokenizerEngineTests` (sans vocabulaire réel) |

**Décision** : **passe**, avec **repli T009** actif — `MSigLIPTokenizer` s’appuie sur `swift-transformers` 1.4.0 (`Tokenizers` + `Hub`) pour lire `tokenizer.json` hors ligne, plus retrait `/ < >` et remplissage à 64 dans `MSigLIPTokenizer.swift`. Un petit moteur Unigram/Viterbi local sert uniquement aux tests du moteur (`MSigLIPUnigramEngine`), pas au vocabulaire mSigLIP en production.
- **Raison** : l’étude formule « aucune dépendance de plus » comme hypothèse non vérifiée ([README](../../docs/05-recherche-semantique/README.md) § 1). Le prototype a prouvé l’égalité avec `swift-transformers`, qui tire sept paquets transitifs (Hub, Jinja, Collections, Crypto, yyjson, EventSource, ASN1) dont une partie sert au réseau : mauvaise adéquation à un sandbox sans réseau et à une application dont GRDB est la seule dépendance. La porte rend le risque borné : on sait tôt si l’écriture maison suffit.
- **Alternatives** : (a) `swift-transformers` d’emblée — fidélité prouvée, coût de dépendance immédiat ; gardé comme repli ; (b) SentencePiece C++ — binaire à fournir ; (c) tokenizer approximatif — écarté : « un écart de prétraitement déplace les vecteurs ».
- **Hors dépôt** : `tokenizer.json` et `spiece.model` ne sont pas dans Git (poids et vocabulaire sous les mêmes conditions que le checkpoint). Les jeux de référence versionnés ne contiennent que des phrases et des identifiants.

### R4 — Lecture en bloc des vecteurs, mêmes garanties

- **Décision** : `SemanticSearchCorpus` (CullingCore) construit par pages de 4 096 lignes depuis `ai_embedding` (`state = 'valid'`, espace actif), valide chaque vecteur (`SemanticVectorFP16.validate`), copie dans un tampon FP16 contigu, et garde pour chaque ligne `(assetID, libraryId, relPath, byteSize, mtime)`. L’éligibilité d’une entrée se décide **à la requête** contre le catalogue courant avec `SemanticSourceBinding.matches(photo:)`.
- **Raison** : C6. Vérifier à la requête (et non à la construction) rend la péremption immédiate sans reconstruire la matrice ; la matrice ne bouge que si l’index a écrit. Le test d’équivalence avec `servedEmbeddingRecord` sur des cas mixtes protège le contrat.
- **Alternatives** : (a) appeler `servedEmbeddingRecord` 30 000 fois — ouvre/ferme le fichier ou sérialise ; trop lent et inutilement coûteux ; (b) sous-requête SQL avec jointure `src_asset` — le fichier `ai_` est séparé, aucune jointure possible (principe IV) ; (c) tout charger en Float32 — 307 Mo à 100 000, sans bénéfice.
- **Invalidation du corpus** : jeton `(vectorSpaceID, encoding_epoch, nombre de lignes valid, max(updated_at))` relu avant chaque requête ; un changement reconstruit. Pas de notification inter-processus.

### R5 — Balayage exact par blocs FP16 → Float32

- **Décision** : conversion `vImageConvert_Planar16FtoPlanarF` par blocs de 4 096 lignes (≈ 12 Mio), `cblas_sgemv` sur le bloc, sélection du top-K par tas borné, départage `(score ↓, relPath ↑ selon `LibraryPathOrder`)`. La mémoire résidente reste la matrice FP16 + un bloc.
- **Raison** : l’étape 0 a validé `cblas_sgemv` ; le FP16 résident divise par deux la mémoire (154 contre 307 Mo à 100 000) et c’est l’optimisation la moins risquée de celles de [05](../../docs/05-recherche-semantique/05-ressources-licences-risques.md). Le 8 bits est laissé à la slice 6.
- **Alternatives** : Float32 résident (plus simple, deux fois plus de mémoire) ; `BNNS`/`MPS` (hors périmètre GPU, [041](../041-indexation-semantique-locale-persistante/spec.md)) ; tri complet de 130 000 scores (7,5 ms mesurés au POC à 100 000 — acceptable mais le tas est plus économe).
- **Déterminisme** : la tolérance scalaire/Accelerate du prototype est 5·10⁻⁴ sur le produit. Les tests de classement utilisent des vecteurs dont les écarts sont très supérieurs ; un test de **quasi-égalité** vérifie que le départage par chemin s’applique seulement aux scores égaux à la précision Float32 du balayage.

### R6 — Entrées présentées avant classement

- **Décision** : le classement reçoit `[BrowseEntry]` (après filtres et regroupement) et non `[Photo]`. Le vecteur d’une entrée est celui de `identity` (JPEG pour un couple). Une entrée sans vecteur servi n’est pas classée.
- **Raison** : [04](../../docs/05-recherche-semantique/04-fonctionnement-et-experience.md) § 2 : prendre 200 fichiers puis regrouper peut afficher moins de 200 entrées et écarter de meilleures suivantes. Les cinq situations de couple sont consignées dans [contracts/classement.md](contracts/classement.md).

### R7 — Résultat figé, recalcul de classement sans réencodage

- **Décision** : la requête (texte, vecteur) vit dans une session ; changer vue/filtre/ordre recalcule le classement avec le **même vecteur** ; « Actualiser » reconstruit le corpus puis reclasse ; la sélection suit les règles existantes de `publishedSelection`.
- **Raison** : [04](../../docs/05-recherche-semantique/04-fonctionnement-et-experience.md) § 9 « le résultat affiché ne bouge pas quand l’analyse avance ». Réencoder un texte pour un changement de filtre coûterait et ferait varier le résultat sans raison.

### R8 — Pas de plancher, pas de score

- **Décision** : aucun seuil, aucun nombre. Texte de proximité seulement.
- **Raison** : l’étalonnage du plancher est reporté à la slice 4 ; un score a été jugé omissible ([04](../../docs/05-recherche-semantique/04-fonctionnement-et-experience.md) § 9). Les omettre évite d’afficher un nombre qu’un utilisateur lirait comme une certitude. Précédent : `TechnicalCopy.forbiddenWords`, `ViewerText.forbiddenWords`.

### R9 — Déclenchement de l’analyse explicite

- **Décision** : bouton dans le panneau « Contenu » et dans l’en-tête du résultat ; il appelle `startSemanticIndexing()` de la 041. Progression publiée par `semanticIndexingStatus`.
- **Raison** : la 041 a choisi « aucun démarrage automatique » ; le premier lancement dure longtemps et consomme de la chaleur et du disque ; l’utilisateur doit décider. La pause, la suspension sur chaleur ou batterie sont la slice 2.

### R10 — Plafond mémoire de la matrice

- **Décision** : 130 000 vecteurs. Au-delà, refus explicite.
- **Raison** : [04](../../docs/05-recherche-semantique/04-fonctionnement-et-experience.md) § 4 « la matrice a une taille connue ; dépasser le plafond arrête plutôt que de grandir sans limite ». Un plafond honnête vaut mieux qu’une promesse non mesurée sur 8 Gio.

### R11 — Cycle de vie du modèle de texte

- **Décision** : chargé à la première requête, déchargé après 300 s sans requête, annulable pendant le chargement. Pas d’encodeur d’image chargé pour la recherche.
- **Raison** : mesures du POC : pic ≈ 1,06 Go dominé par texte + index ; **la baisse du pic après libération n’est pas démontrée**. La slice libère la référence et mesure le `phys_footprint` courant (T036) ; elle ne promet pas plus.

### R12 — Où vit l’état de recherche

- **Décision** : un contrôleur `ContentSearchController` (cible `MediaHubCulling`), propriétaire de la session, de la génération et du `WorkScope`, publié par `AppModel` comme `contentSearch: ContentSearchState`. Le classement lui-même (corpus, balayage, entrées) est dans `CullingMedia`/`CullingCore`, **sans dépendance à SwiftUI**.
- **Raison** : même découpage que la 041 (`SemanticIndexingCoordinator`) et le visualiseur (`ViewerController`). Facilite les tests hors fenêtre.

## 2. Risques et questions restantes

| Risque | Mitigation | Reste ouvert |
|---|---|---|
| Tokenizer maison inexact | Porte T008 + repli T009 | Coût du repli (dépendances) |
| Modèle de texte compilé non fourni | Script documenté, paquet produit à la main | Distribution du modèle (041) |
| Fidélité du contrôle de 3 phrases | Vecteurs de référence tirés du prototype Python | Qualité sur la photothèque réelle |
| Fil principal gelé pendant la construction du corpus | Pages, hors fil, annulable | Mesure T036 |
| Reconstruction du corpus pendant une analyse longue | Jeton d’invalidation, « Actualiser » explicite, pas de reconstruction automatique par requête si le jeton est inchangé | Coût à 100 000 |
| Mémoire sur 8 Gio | Plafond, déchargement texte | **Non mesuré** |
| Texte du résultat compris comme certitude | Mots interdits testés, note de limites | Compréhension réelle (essai manuel) |

## 3. Écarts à signaler (constitution, gouvernance)

- **Constitution** : aucun amendement requis. Core ML et Accelerate sont des composants du système, comme dans la 041. Aucun nouveau droit d’accès aux fichiers : le sélecteur de dossier utilise le droit `user-selected.read-write` déjà présent, en **lecture** ; la copie s’écrit dans Application Support.
- **Étude** : [04](../../docs/05-recherche-semantique/04-fonctionnement-et-experience.md) § 9 propose « Afficher 200 de plus » et un plancher ; ils sont reportés à la slice 4 de [07](../../docs/05-recherche-semantique/07-slices-possibles.md), en accord avec le tableau de ce document.
- **041** : `tokenizerRevision` de l’espace d’image n’est pas modifié (R2).
