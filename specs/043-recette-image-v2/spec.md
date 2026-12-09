# Feature Specification : Recette d’image v2 (orientation + décodage rapide)

**Feature Branch** : `043-recette-image-v2` (répertoire de la spécification ; cette commande n’a pas créé de branche git)

**Created** : 2026-12-09

**Status** : **Spécifiée, planifiée, tâches écrites (2026-12-09)** ; mesures M1–M5 exécutées en Release sur échantillon fixe ([measures.md](measures.md)) ; **aucune** ligne de code applicatif de production dans cette passe.

**Input** : La [slice 042](../042-recherche-par-contenu/spec.md) a livré la recherche par contenu et l’analyse HEIC/HEIF avec la recette `pillow-bicubic-v1` de la [041](../041-indexation-semantique-locale-persistante/spec.md). Les mesures ont montré deux défauts structurels : portraits encodés sur le côté (orientation EXIF ignorée) et débit d’analyse trop faible en Debug. Cette slice introduit une **nouvelle recette de prétraitement** et un **nouvel espace vectoriel d’image** (mêmes poids mSigLIP), sans changer le manifeste image v1 ni servir les anciens vecteurs.

**Références** : [measures.md](measures.md), [docs/05-recherche-semantique/](../../docs/05-recherche-semantique/), [041 contrats espace](../041-indexation-semantique-locale-persistante/contracts/versionnement-vector-space.md), [042 réserve orientation](../042-recherche-par-contenu/spec.md), [042 interface couverture](../042-recherche-par-contenu/spec.md) (US3).

## Problème (faits mesurés en 042)

1. **Orientation** : sur 64 HEIC et un échantillon JPEG, le cosinus entre vecteur brut et vecteur redressé a une médiane ~0,89 ; 29/31 photos tournées sous 0,95. Les portraits iPhone sont encodés tels que stockés.
2. **Vitesse** : ~3 s/JPEG et ~8,8 s/HEIC en **build Debug**, sans parallélisme (estimation ~67 h pour 81 000 photos). Non mesuré en Release dans l’application avant cette slice.
3. **Coût de changement** : corriger l’orientation **ou** le décodage change l’espace d’image → **une seule** slice pour les deux et **une seule** réindexation.

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Portraits et paysages dans le bon sens (Priority: P1)

L’utilisateur cherche « enfant », « portrait » ou « chien » dans son mode Contenu. Les photos prises au téléphone en portrait ressortent parmi les proches **dans le sens attendu**, parce que l’analyse a appliqué l’orientation avant le redimensionnement, comme le ferait un afficheur photo.

**Why this priority** : sans cela, la recherche par contenu est fausse sur une grande partie d’une bibliothèque iPhone sans que l’utilisateur le sache.

**Independent Test** : fixtures synthétiques JPEG orientation 1 vs copies tournées EXIF 3/6/8 (pixels + tag) ; cosinus entre vecteur de l’original et de la copie **≥ 0,99** pour la recette v2 ; la recette v1 documentée en test opt-in reste **sous** ce seuil.

**Acceptance Scenarios** :

1. **Given** une photo JPEG ou HEIC avec orientation EXIF ≠ 1, **When** elle est analysée avec la recette v2, **Then** le vecteur est invariant à une permutation d’orientation équivalente à un affichage redressé (critère cosinus ≥ 0,99 sur paires synthétiques).
2. **Given** une photo orientation 1, **When** elle est analysée en v2, **Then** le recouvrement du top-10 sur requêtes de référence reste ≥ au seuil convenu dans [contracts/pretraitement-image-v2.md](contracts/pretraitement-image-v2.md) par rapport à la recette actuelle sur photos orientation 1.

---

### User Story 2 — Bibliothèque analysable en un temps raisonnable (Priority: P1)

L’utilisateur lance « Analyser le contenu des photos » sur une bibliothèque de dizaines de milliers de fichiers. L’analyse avance sensiblement plus vite qu’avec la recette v1 mesurée en Release sur le même matériel, sans figer l’application.

**Why this priority** : à ~3–9 s par photo, une grande bibliothèque reste hors de portée pratique.

**Independent Test** : mesures Release sur échantillon fixe ([measures.md](measures.md) M1, M3) ; parallélisme borné documenté ; QoS indexation inchangée ou améliorée sans régression de réactivité UI (essai manuel checklist).

**Acceptance Scenarios** :

1. **Given** la recette v2 retenue (`thumb512-transform`, voir [measures.md](measures.md)), **When** on encode un lot JPEG/HEIC en Release, **Then** la médiane temps total par photo est **≤ ~200 ms** sur l’échantillon de référence (M1 : 168 ms médiane, 294 ms p90) — **à revalider dans l’application** (SC-004).
2. **Given** l’analyse en cours, **When** l’utilisateur fait défiler la grille, **Then** le fil principal ne reste pas bloqué au-delà du budget de réactivité hérité de la 041/044 (mesure fil principal : **à mesurer** en app si le test opt-in ne suffit pas).

---

### User Story 3 — Ancienne analyse clairement obsolète (Priority: P1)

L’utilisateur a déjà analysé avec la recette v1 (`pillow-bicubic-v1`). Après mise à jour, le mode Contenu indique que les vecteurs existants ne servent plus pour la recherche : **analyse ancienne, à refaire** — compteurs et panneau « Détails » de la 042 — sans démarrage automatique et sans mélange silencieux d’espaces.

**Why this priority** : servir d’anciens vecteurs « de travers » après correction serait pire que d’afficher un manque.

**Independent Test** : index temporaire avec vecteurs espace v1 ; application active espace v2 → `servedEmbedding` / corpus recherche **ne** renvoie pas v1 ; UI compte « à réanalyser » inclut les photos uniquement v1.

**Acceptance Scenarios** :

1. **Given** des vecteurs valides en espace v1, **When** l’espace actif devient v2, **Then** aucun vecteur v1 n’est servi pour le classement ([contracts/espace-vectoriel-v2.md](contracts/espace-vectoriel-v2.md)).
2. **Given** couverture partielle v1, **When** l’utilisateur ouvre Contenu, **Then** les textes et compteurs suivent [contracts/interface-reanalyse.md](contracts/interface-reanalyse.md) ; le bouton d’analyse reste explicite.
3. **Given** un paquet modèle importé avant la slice, **When** l’application démarre, **Then** le manifeste texte déclare le `pairedImageVectorSpaceID` v2 ou l’import est refusé avec raison lisible (pas de couplage faux).

---

### User Story 4 — Qualité de classement préservée (Priority: P2)

L’utilisateur ne voit pas la différence de « pertinence » sur ses requêtes habituelles, au sens du recouvrement du top-10, entre l’ancienne et la nouvelle recette sur un échantillon de requêtes documenté.

**Independent Test** : [measures.md](measures.md) M5 ; seuil minimal de recouvrement moyen dans le contrat prétraitement.

---

## Exigences fonctionnelles

| ID | Exigence |
|----|----------|
| FR-001 | La recette v2 MUST appliquer l’orientation EXIF (équivalent affichage redressé) **avant** redimensionnement bicubique 256×256 et normalisation, pour JPEG, PNG et HEIC/HEIF pris en charge par l’encodeur. |
| FR-002 | La recette v2 MUST utiliser un `preprocessRecipe` et un `id` d’espace vectoriel **distincts** de `msiglip-8952a4e-pillow-bicubic-v1-fp16-768` ; le manifeste image v1 (SHA-256 `e1550aacc87b31798a70a557e03e0c6169c2294afd8169eb40307c0d591102dd`) MUST rester inchangé en dépôt. |
| FR-003 | Les poids Core ML image MUST rester ceux du paquet FP16 existant ; seul le pipeline amont change. |
| FR-004 | Les vecteurs dont l’espace n’est pas l’espace image **actif** MUST NOT être servis pour la recherche ni pour le comptage « analysées » de la couverture v2. |
| FR-005 | L’interface MUST signaler les photos encore en analyse v1 ou sans vecteur v2 comme nécessitant une **réanalyse** (libellés [contracts/interface-reanalyse.md](contracts/interface-reanalyse.md)). |
| FR-006 | Aucune réindexation MUST NOT démarrer automatiquement au détectage d’espace obsolète (cohérent 041/042). |
| FR-007 | Le manifeste texte importé MUST déclarer `pairedImageVectorSpaceID` = id v2 ; l’outil `outils/ajouter-manifeste-texte.py` et `SemanticModelStore` MUST être alignés ([research.md](research.md) §1). |
| FR-008 | Le couple DNG+JPEG MUST rester encodé sur le JPEG uniquement ; les règles 039/041 inchangées. |
| FR-009 | `computeUnits` Core ML image MUST rester **cpuOnly** sauf décision documentée contraire. |
| FR-010 | Les tests automatisés MUST utiliser des doubles déterministes par défaut ; les essais Core ML réels restent opt-in (constitution V). |

## Cas limites

- Photo orientation inconnue ou tag invalide → traiter comme orientation 1 **ou** échec explicite documenté dans le contrat (choix tranché en implémentation).
- PNG sans EXIF mais avec dimensions aberrantes → plafonds `maxDecodePixels` / vignette inchangés.
- Fichier remplacé sur disque après analyse v1 → reste « à réanalyser » ; pas de migration de vecteur entre espaces.
- Paquet importé avec ancien `pairedImageVectorSpaceID` → état « modèle à mettre à jour » ; pas de recherche jusqu’à import d’un paquet texte couplé v2.
- Parallélisme : dépassement charge CPU → bornes héritées 041/044 (file, limite encodages lourds).

## Hors périmètre

- DNG seul, TIFF, GIF, WebP pour l’analyse de contenu (inchangé 042).
- Pause/chaleur/batterie, politique de débit adaptatif (slice **044**).
- Modèle embarqué dans le `.app` (slice **045**).
- Plancher « rien ne ressort » / score affiché (slices **046**–**047**).
- Purge physique des lignes `ai_` v1 (laissée à slice ultérieure sauf nécessité de cohérence).
- Changement de poids ou de dimension d’embedding.

## Critères de succès

| ID | Critère | Preuve |
|----|---------|--------|
| SC-001 | Invariance orientation : cosinus ≥ **0,99** original vs copie tournée EXIF 3/6/8 sur échantillon synthétique | Tests + [measures.md](measures.md) M4 |
| SC-002 | Fidélité orientation 1 : cosinus vs recette v1 ≥ seuil contrat sur échantillon réel orientation 1 | M2, contrat prétraitement |
| SC-003 | Recouvrement top-10 moyen ≥ seuil contrat entre v1 et v2 sur requêtes diagnostic | M5 |
| SC-004 | Débit Release : médiane temps/photo ≤ budget **proposé** depuis M1/M3 (non promis produit tant que non mesuré in-app) | [measures.md](measures.md), checklist essai manuel |
| SC-005 | Aucun vecteur v1 servi quand v2 actif | Tests mutation cible + `SemanticIndex` |
| SC-006 | Textes utilisateur conformes au contrat réanalyse ; mots interdits 042 inchangés pour la recherche | `ContentSearchTextTests` étendus / contrat |

## Hypothèses

- Le goulot principal de la v1 est le décodage pleine résolution + bicubique (confirmé ou infirmé par M1 ; **porte de décision** dans [tasks.md](tasks.md) si M1 contredit).
- Une vignette ImageIO avec `CreateThumbnailWithTransform` + resize 256 peut tenir les seuils SC-002/SC-003 (recommandation provisoire : [measures.md](measures.md)).
- La migration peut se faire **sans** migration `catalog.sqlite` ni changement de schéma `ai_` : nouvelle ligne `ai_vector_space`, vecteurs v2 en parallèle, règle de service (research §7).
- L’utilisateur accepte de relancer l’analyse complète une fois après mise à jour (question bloquante utilisateur).

## Questions bloquantes (décision utilisateur)

Voir bilan de session : réindexation acceptée, seuil de fidélité, traitement du paquet déjà importé.