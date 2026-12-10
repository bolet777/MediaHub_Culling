# Feature Specification : Modèle sémantique embarqué dans l'application

**Feature Branch** : `045-modele-embarque` (répertoire de la spécification ; cette commande n'a pas créé de branche git)

**Created** : 2026-12-10

**Status** : **Spécifiée, planifiée, tâches écrites (2026-12-10)** ; **aucune implémentation** dans cette passe.

**Input** : L'utilisateur ne choisit plus ni n'importe un modèle pour utiliser la recherche par contenu. Le paquet mSigLIP complet (image ~176 Mo, texte ~530 Mo, tokenizer ~16 Mo, manifestes 042/043) est **copié dans le `.app` au moment du build**, vérifié par empreintes, et la fonction est **prête au premier lancement** (analyse toujours explicite ; pas de téléchargement).

**Références** : [042 recherche par contenu](../042-recherche-par-contenu/spec.md) (import, `SemanticModelStore`, contrats), [043 recette image v2](../043-recette-image-v2/spec.md) (`msiglipImageFP16V2`, `loadProductionImageWeights`), [041 indexation](../041-indexation-semantique-locale-persistante/spec.md), [07-slices-possibles.md](../../docs/05-recherche-semantique/07-slices-possibles.md) (slice 045).

## Point de départ (code au 2026-12-10)

| Constat | Détail | Conséquence 045 |
|---|---|---|
| Production sans modèle | `SemanticIndexingServices.productionUnconfigured()` tant qu'aucun paquet n'est sous Application Support | Le chemin production doit résoudre le paquet **embarqué** par défaut |
| Import obligatoire aujourd'hui | US2 de la 042 : panneau « Importer un modèle… » si `noModel` | Premier lancement : état **prêt** sans import ; panneau centré sur l'**analyse**, pas sur le modèle |
| Priorité dev actuelle | `SemanticModelLaunch.refresh` teste `MEDIAHUB_SEMANTIC_MODEL_ROOT` **avant** Application Support | Ordre de résolution à redéfinir (embarqué, remplacement explicite, secours dev) |
| Paquet v2 | Espace actif `msiglip-8952a4e-exif-thumb-bicubic-v2-fp16-768`, manifeste texte couplé | Le paquet embarqué MUST être le **paquet v2** (mêmes empreintes que la recette de build documentée) |
| Poids hors Git | NOTICE : « weights are NOT vendored » ; `.gitignore` couvre `.build/` seulement | Source de build hors dépôt + `.gitignore` étendu pour le cache local de paquet |
| Scripts | `run-app.sh` / `install-app.sh` assemblent le bundle et signent ; pas encore de copie modèle | Une étape **copier + vérifier manifeste** avant `codesign`, échec clair si source absente |

## Clarifications

### Décisions prises (confirmées utilisateur 2026-12-10)

| # | Question | Décision | Motivation |
|---|---|---|---|
| Q1 | L'import manuel reste-t-il ? | **Oui, en réglage avancé** « Remplacer le modèle… » (même contrat 042, copie Application Support). Le parcours par défaut ne montre plus « Importer » au premier lancement. | Paquet de labo / version plus récente ; tests opt-in ; slice future « changer de modèle ». |
| Q2 | Priorité embarqué vs importé ? | **Embarqué par défaut** : un import Application Support **sans** action « Remplacer » est **ignoré** pour le runtime. **Remplacement explicite** fait gagner l'import jusqu'à « Rétablir le modèle fourni avec l'application ». `MEDIAHUB_SEMANTIC_MODEL_ROOT` = secours dev (priorité la plus haute). | Évite deux vérités silencieuses. |
| Q3 | Modèle embarqué corrompu ou absent (build sans source) ? | **Build** : scripts échouent avec message (source manquante ou empreinte invalide). **Runtime** : état `invalid` identique à la 042 (« modèle endommagé ») + indication de réinstaller l'application ; pas de recherche ni d'analyse. | Pas de demi-application ; développeur corrigé au build, utilisateur au support / réinstall. |
| Q4 | Tests UI / AppModel sans modèle réel ? | **Inchangé** : doubles déterministes, `SemanticModelStore` injectable, `productionUnconfigured` ou hôte mock pour les suites existantes ; aucun test par défaut ne lit `Bundle.main` ni un paquet de ~720 Mo. | Constitution V ; suite CI rapide. |

### Questions bloquantes

| ID | Sujet | Statut |
|---|---|---|
| **BLOQUANT-L1** | **Redistribution commerciale** du checkpoint mSigLIP révision `8952a4eafcde3cb7ab46b1dd629b33f8784ca9c6` + artefacts tokenizer : l'étude cite Apache-2.0 sur la fiche Hugging Face [M3] mais **aucun avis juridique** n'a validé l'embarquage dans un produit distribuable. | **Accord utilisateur** : implémenter l'embarqué ; **clôture release avec réserve** « licences non validées juridiquement » tant que L1/L2 ne sont pas clos. Voir [research.md](research.md) § licences. |
| **BLOQUANT-L2** | Texte de licence **à inclure dans le bundle** (NOTICE + éventuellement copie Apache-2.0 / attribution HF) : contenu exact et emplacement final (Resources vs panneau Réglages) **à valider** avec L1. | **Non tranché** — ne pas inventer un texte légal complet dans le code sans accord. |

Les décisions Q1–Q4 ne sont pas bloquantes pour l'implémentation technique interne ; L1–L2 le sont pour **distribution hors usage personnel**.

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Première ouverture : recherche par contenu sans import (Priority: P1)

L'utilisateur installe ou lance l'application pour la première fois, ouvre le mode « Contenu » : il voit que le modèle est **déjà disponible** (pas d'étape d'import). Il peut lancer l'analyse des photos de la bibliothèque affichée et faire une recherche dès qu'il existe des vecteurs v2.

**Why this priority** : c'est la promesse produit de la slice.

**Independent Test** : hôte de test avec paquet embarqué **mock** (manifestes + artefacts factices légers) ou injection de `bundleRoot` ; aucun sélecteur de dossier sur le parcours nominal ; état `ready` sans fichier sous `SemanticModel/` Application Support.

**Acceptance Scenarios** :

1. **Given** une installation fraîche sans dossier `SemanticModel/` utilisateur, **When** l'utilisateur ouvre « Contenu », **Then** l'état n'est pas `noModel` et le panneau ne propose pas « Importer un modèle… » en action principale.
2. **Given** le paquet embarqué valide, **When** l'application démarre, **Then** `SemanticModelLaunch` aboutit à `ready` sans copie vers Application Support.
3. **Given** aucune photo analysée, **When** l'utilisateur ouvre « Contenu », **Then** le panneau propose l'analyse explicite (comme 042), pas l'import.

---

### User Story 2 — Build reproductible sans poids dans Git (Priority: P1)

Le développeur construit avec `./Scripts/run-app.sh` ou `./Scripts/install-app.sh`. Si le paquet source est absent ou invalide, le build **échoue avant signature**. Si la source est valide, le `.app` contient le paquet complet sous `Contents/Resources/` et les empreintes correspondent aux manifestes.

**Why this priority** : sans cela, l'embarqué n'existe pas pour les testeurs.

**Independent Test** : test script (comme `RunAppScriptTests`) vérifie la présence du hook « copie sémantique » et le refus si variable source vide ; test opt-in avec vraie source locale.

**Acceptance Scenarios** :

1. **Given** `MEDIAHUB_SEMANTIC_MODEL_SOURCE` pointant vers un paquet v2 valide, **When** le script assemble le bundle, **Then** la re-vérification des SHA-256 du manifeste image + texte réussit **après** copie et **avant** `codesign`.
2. **Given** source absente ou empreinte incorrecte, **When** le script assemble le bundle, **Then** échec avec message lisible (pas de `.app` signé partiel pour le flux nominal).
3. **Given** un clone Git seul, **When** build sans source configurée, **Then** échec documenté (quickstart : préparer le paquet hors dépôt).

---

### User Story 3 — Migration : import utilisateur existant (Priority: P1)

L'utilisateur avait importé un paquet en 042/043. Après mise à jour avec modèle embarqué : les vecteurs v2 déjà calculés restent servis si l'espace est identique ; pas de réindexation forcée si le manifeste embarqué a les **mêmes empreintes** que l'import.

**Why this priority** : éviter punir les early adopters.

**Independent Test** : catalogue + `ai_` temporaires avec vecteurs v2 ; paquet Application Support avec même `packageID` (empreinte manifeste texte) que l'embarqué ; compteurs et recherche inchangés après « migration » simulée.

**Acceptance Scenarios** :

1. **Given** vecteurs v2 valides et import dont l'empreinte égale celle du paquet embarqué, **When** l'application démarre sur la nouvelle version, **Then** la couverture « analysées » et le classement restent cohérents ; aucune invalidation des vecteurs pour changement d'espace.
2. **Given** import avec **autre** empreinte (autre build de conversion), **When** l'utilisateur n'a pas utilisé « Remplacer », **Then** l'embarqué sert ; les vecteurs restent valides seulement si l'espace vectoriel est inchangé ; sinon les textes 043 « réanalyse » s'appliquent (pas de mélange).
3. **Given** import plus ancien (couplage v1), **When** l'utilisateur démarre, **Then** comportement 043 inchangé (`reimportRequired`) jusqu'à remplacement par paquet v2.

---

### User Story 4 — Remplacement avancé et rétablissement (Priority: P2)

Dans Réglages (ou équivalent avancé), « Remplacer le modèle… » conserve le contrat d'import 042. « Rétablir le modèle fourni avec l'application » supprime le remplacement et revient au paquet embarqué.

**Independent Test** : import synthétique puis rétablissement ; vérifie qu'une seule source active est utilisée par `SemanticIndexingServices`.

**Acceptance Scenarios** :

1. **Given** un remplacement valide, **When** l'utilisateur cherche par contenu, **Then** c'est le paquet **importé** qui charge encodeurs et tokenizer (dossier hashé Application Support).
2. **Given** un remplacement, **When** l'utilisateur rétablit le modèle embarqué, **Then** le dossier de remplacement est retiré ; index `ai_` intact.

---

### User Story 5 — Intégrité sans re-hasher 720 Mo à chaque lancement (Priority: P2)

Au lancement, l'application valide le paquet embarqué en temps négligeable sauf premier lancement après mise à jour ou marqueur absent.

**Independent Test** : tests unitaires sur la logique de marqueur (jetable) ; opt-in chronométré.

**Acceptance Scenarios** :

1. **Given** marqueur embarqué cohérent avec les manifestes, **When** lancement subséquent même version build, **Then** pas de lecture intégrale des ~720 Mo pour SHA (détail [research.md](research.md) § intégrité).
2. **Given** mise à jour application (build reference change), **When** premier lancement, **Then** vérification complète des empreintes manifestées **une fois**, puis cache du résultat.

---

### Edge Cases

- **Sandbox** : Core ML charge les `.mlmodelc` depuis `Contents/Resources` du bundle signé ; pas de compilation à l'exécution.
- **Taille disque** : l'utilisateur n'a plus la duplication systématique Application Support (~720 Mo) sauf remplacement explicite.
- **Développement** : `MEDIAHUB_SEMANTIC_MODEL_ROOT` force un paquet sans rebuild (comportement actuel, priorité dev).
- **CI sans paquet** : build script échoue ou variante `CULLING_SKIP_EMBED_SEMANTIC_MODEL=1` **uniquement** pour bundles de test isolés (`run-app.sh --isolated`) — à figer en implémentation si nécessaire pour `app-test`.
- **Tokenizer** : chargé uniquement depuis le dossier hashé du paquet actif (embarqué ou importé), jamais depuis Git.

## Requirements *(mandatory)*

### Functional Requirements

| ID | Exigence |
|---|---|
| FR-001 | Le paquet embarqué MUST respecter [contracts/paquet-embarque.md](contracts/paquet-embarque.md) : mêmes manifestes, empreintes et couplage image/texte v2 que le paquet de référence build. |
| FR-002 | `Scripts/run-app.sh` et `Scripts/install-app.sh` MUST copier le paquet depuis `MEDIAHUB_SEMANTIC_MODEL_SOURCE` (défaut documenté) vers `Contents/Resources/SemanticModelBundle/` **avant** signature, avec vérification des empreintes ; **aucune autre modification** du comportement des scripts (arrêt/relance, catalogue, bundle id). |
| FR-003 | Aucun octet de poids MUST être commité dans Git ; `.gitignore` MUST exclure le répertoire cache de paquet proposé. |
| FR-004 | Au runtime, la résolution du paquet actif MUST suivre [contracts/resolution-paquet.md](contracts/resolution-paquet.md) (dev override → remplacement utilisateur → embarqué). |
| FR-005 | Les garanties 042/043 MUST être conservées : pas de réseau, tokenizer depuis le paquet actif, `loadProductionImageWeights` + espace v2, refus couplage v1. |
| FR-006 | L'intégrité MUST suivre la stratégie [research.md](research.md) § intégrité (hash complet au build ; marqueur + cache versionné au runtime). |
| FR-007 | Migration MUST préserver vecteurs v2 lorsque l'espace et les empreintes manifestes sont inchangés ([contracts/migration.md](contracts/migration.md)). |
| FR-008 | UI : le parcours nominal MUST NOT exiger d'import ; réglage avancé conserve import / retrait / rétablissement (FR avancés alignés 042). |
| FR-009 | `Resources/NOTICE-SemanticIndexing.txt` MUST être mis à jour pour l'embarquage (provenance, révision, obligations connues) ; textes légaux complets soumis à **BLOQUANT-L1/L2**. |
| FR-010 | Les tests automatisés par défaut MUST NOT dépendre du paquet réel ; doubles et injection inchangés en philosophie (042/043). |

### Non-Functional Requirements

| ID | Exigence |
|---|---|
| NFR-001 | Mesures Release documentées dans [measures.md](measures.md) : taille `.app`, premier chargement modèle texte, mémoire pic (cibles M1–M3). |
| NFR-002 | Premier lancement après install : validation embarquée < 2 s sur machine de référence **après** cache initial (hypothèse à mesurer ; pas d'assertion CI sur durée). |
| NFR-003 | Signature et sandbox : chargement Core ML depuis ressources signées validé manuellement ou test opt-in (M4). |

### Success Criteria

| ID | Critère |
|---|---|
| SC-001 | Install fraîche : mode Contenu atteignable en état « prêt » sans import utilisateur. |
| SC-002 | Build sans source valide : échec explicite des scripts. |
| SC-003 | Utilisateur avec vecteurs v2 et même empreinte de paquet : pas de réindexation imposée par la seule mise à jour 045. |
| SC-004 | `swift test` par défaut : 0 dépendance au paquet 720 Mo (hors tests opt-in existants). |
| SC-005 | [measures.md](measures.md) rempli pour M1–M4 après implémentation. |

## Assumptions

- Le paquet de référence est celui produit pour 042/043 v2 (manifeste image SHA `e1550aac…`, texte couplé v2), aujourd'hui souvent dans `.build/culling-042-paquet-demo` en local.
- Emplacement source par défaut proposé : **`$REPO_ROOT/.vendor/semantic-msiglip-paquet-v2/`** (hors `.build`, supprimable, documenté dans quickstart) ; surcharge par `MEDIAHUB_SEMANTIC_MODEL_SOURCE`.
- L'analyse des photos reste **explicite** (042) ; seule la **disponibilité du modèle** devient automatique.

## Out of Scope

- Téléchargement du modèle par l'application.
- Changement de poids ou d'espace vectoriel sans nouvelle slice.
- Slice 046/047 (plancher de score, qualité requête).
- Validation juridique finale (BLOQUANT-L1) — documentée, pas simulée.